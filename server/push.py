"""push.py — optional Web Push (phone notifications) for crewers-server.

Standard library + the optional `cryptography` package (pip install cryptography).
Without it every function is a safe no-op and available() returns False.

- RFC 8291 message encryption (aes128gcm, RFC 8188), RFC 8292 VAPID (ES256 JWT).
- State lives in <state_dir>/vapid.json (key pair) and <state_dir>/push.json (subscriptions), both mode 600.
- Only a title, a short body and a tag are sent. Payloads and keys are never logged.
"""
import base64, hashlib, hmac, json, os, struct, time
import urllib.error, urllib.request
from urllib.parse import urlparse

try:
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives import hashes, serialization
    _OK = True
except Exception:  # missing or broken install -> feature off
    _OK = False

MAX_SUBS = 5
TTL = 600
RS = 4096
SUB_EMAIL = "mailto:noreply@example.com"
ALLOWED_HOSTS = ("fcm.googleapis.com", "updates.push.services.mozilla.com", "web.push.apple.com")
ALLOWED_SUFFIX = ".notify.windows.com"
MAX_ENDPOINT = 1024


def available():
    return _OK


# ---------- helpers ----------
def b64u(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode("ascii")


def b64u_dec(s):
    if not isinstance(s, str) or not s or len(s) > 200:
        raise ValueError("bad b64")
    if not all((c.isascii() and c.isalnum()) or c in "-_=" for c in s):
        raise ValueError("bad b64")
    s = s.rstrip("=")
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def _write600(path, data):
    tmp = "%s.tmp%d" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, json.dumps(data).encode())
    finally:
        os.close(fd)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def _read(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return default


def _hmac(key, data):
    return hmac.new(key, data, hashlib.sha256).digest()


# ---------- VAPID keys ----------
def _pub_bytes(priv):
    return priv.public_key().public_bytes(serialization.Encoding.X962,
                                          serialization.PublicFormat.UncompressedPoint)


def _load_key(state_dir):
    """Return the VAPID private key, creating <state_dir>/vapid.json (600) if needed."""
    path = os.path.join(state_dir, "vapid.json")
    d = _read(path, {})
    try:
        priv = ec.derive_private_key(int.from_bytes(b64u_dec(d["d"]), "big"), ec.SECP256R1())
        os.chmod(path, 0o600)
        return priv
    except Exception:
        pass
    priv = ec.generate_private_key(ec.SECP256R1())
    raw_d = priv.private_numbers().private_value.to_bytes(32, "big")
    os.makedirs(state_dir, mode=0o700, exist_ok=True)
    _write600(path, {"d": b64u(raw_d), "pub": b64u(_pub_bytes(priv))})
    return priv


def vapid_public_key(state_dir):
    """urlsafe-b64 uncompressed P-256 public key for PushManager.subscribe(applicationServerKey)."""
    if not _OK:
        return ""
    return b64u(_pub_bytes(_load_key(state_dir)))


def vapid_header(priv, endpoint, now=None):
    u = urlparse(endpoint)
    aud = "%s://%s" % (u.scheme, u.netloc)
    now = int(now if now is not None else time.time())
    h = b64u(json.dumps({"typ": "JWT", "alg": "ES256"}, separators=(",", ":")).encode())
    c = b64u(json.dumps({"aud": aud, "exp": now + 12 * 3600, "sub": SUB_EMAIL}, separators=(",", ":")).encode())
    signing = ("%s.%s" % (h, c)).encode()
    r, s = decode_dss_signature(priv.sign(signing, ec.ECDSA(hashes.SHA256())))
    jwt = "%s.%s.%s" % (h, c, b64u(r.to_bytes(32, "big") + s.to_bytes(32, "big")))
    return "vapid t=%s, k=%s" % (jwt, b64u(_pub_bytes(priv)))


# ---------- subscriptions ----------
def _valid_endpoint(ep):
    if not isinstance(ep, str) or not ep or len(ep) > MAX_ENDPOINT:
        return False
    if "@" in ep or any(ord(ch) <= 32 or ord(ch) == 127 or ch == "\\" for ch in ep):
        return False
    try:
        u = urlparse(ep)
        port = u.port
    except ValueError:
        return False
    if u.scheme != "https" or u.username or u.password or port not in (None, 443):
        return False
    host = (u.hostname or "").lower()
    if not host or host != u.netloc.lower().split(":")[0]:
        return False
    return host in ALLOWED_HOSTS or (host.endswith(ALLOWED_SUFFIX) and len(host) > len(ALLOWED_SUFFIX))


def validate(sub):
    """Return a clean {'endpoint', 'keys': {'p256dh', 'auth'}} dict, or None."""
    if not isinstance(sub, dict):
        return None
    ep = sub.get("endpoint")
    keys = sub.get("keys")
    if not _valid_endpoint(ep) or not isinstance(keys, dict):
        return None
    try:
        p = b64u_dec(keys.get("p256dh"))
        a = b64u_dec(keys.get("auth"))
    except Exception:
        return None
    if len(p) != 65 or p[0] != 4 or len(a) != 16:
        return None
    if _OK:
        try:
            ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), p)
        except Exception:
            return None
    return {"endpoint": ep, "keys": {"p256dh": b64u(p), "auth": b64u(a)}}


def _subs(state_dir):
    s = _read(os.path.join(state_dir, "push.json"), [])
    return [x for x in s if validate(x)] if isinstance(s, list) else []


def _save(state_dir, subs):
    os.makedirs(state_dir, mode=0o700, exist_ok=True)
    _write600(os.path.join(state_dir, "push.json"), subs[-MAX_SUBS:])


def add_subscription(state_dir, sub):
    clean = validate(sub)
    if not clean:
        return False
    subs = [x for x in _subs(state_dir) if x["endpoint"] != clean["endpoint"]]
    subs.append(clean)
    _save(state_dir, subs)
    return True


def remove_all(state_dir):
    try:
        os.remove(os.path.join(state_dir, "push.json"))
    except FileNotFoundError:
        pass


# ---------- RFC 8291 encryption ----------
def encrypt(payload, ua_pub, auth, salt=None, as_priv=None):
    """aes128gcm body: salt(16) | rs(4) | idlen(1)=65 | as_public(65) | ciphertext."""
    as_priv = as_priv or ec.generate_private_key(ec.SECP256R1())
    salt = salt or os.urandom(16)
    as_pub = _pub_bytes(as_priv)
    ua_key = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), ua_pub)
    ecdh = as_priv.exchange(ec.ECDH(), ua_key)
    prk_key = _hmac(auth, ecdh)
    ikm = _hmac(prk_key, b"WebPush: info\x00" + ua_pub + as_pub + b"\x01")
    prk = _hmac(salt, ikm)
    cek = _hmac(prk, b"Content-Encoding: aes128gcm\x00\x01")[:16]
    nonce = _hmac(prk, b"Content-Encoding: nonce\x00\x01")[:12]
    ct = AESGCM(cek).encrypt(nonce, payload + b"\x02", None)
    return salt + struct.pack("!I", RS) + bytes([len(as_pub)]) + as_pub + ct


def build_payload(title, body, tag):
    tag = "".join(ch for ch in str(tag or "")[:64] if ch.isalnum() or ch in "-_.:")
    return json.dumps({"title": str(title or "")[:60], "body": str(body or "")[:120], "tag": tag},
                      ensure_ascii=False).encode()


# ---------- sending ----------
class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None


_opener = urllib.request.build_opener(_NoRedirect)


def _post(url, data, headers):
    """Return the HTTP status code (0 on network error). Replaced in tests."""
    req = urllib.request.Request(url, data=data, headers=headers, method="POST")
    try:
        with _opener.open(req, timeout=10) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except Exception:
        return 0


def notify(state_dir, title, body, tag):
    """Send to every saved subscription. Returns how many push services accepted it.
    Blocking (network); call it from a background thread."""
    if not _OK:
        return 0
    subs = _subs(state_dir)
    if not subs:
        return 0
    priv = _load_key(state_dir)
    payload = build_payload(title, body, tag)
    sent, keep = 0, []
    for s in subs:
        try:
            data = encrypt(payload, b64u_dec(s["keys"]["p256dh"]), b64u_dec(s["keys"]["auth"]))
            code = _post(s["endpoint"], data, {
                "Authorization": vapid_header(priv, s["endpoint"]),
                "Content-Encoding": "aes128gcm",
                "Content-Type": "application/octet-stream",
                "TTL": str(TTL),
                "Urgency": "normal",
            })
        except Exception:
            code = 0
        if code in (404, 410):
            continue  # subscription expired or revoked: drop it
        keep.append(s)
        if 200 <= code < 300:
            sent += 1
    if len(keep) != len(subs):
        _save(state_dir, keep)
    return sent
