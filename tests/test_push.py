"""Offline tests for server/push.py (no network).  Run: python3 -m unittest tests/test_push.py
Crypto tests skip when the optional `cryptography` package is not installed."""
import hashlib, hmac, json, os, stat, struct, sys, tempfile, unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "server"))
import push  # noqa: E402

needs_crypto = unittest.skipUnless(push.available(), "cryptography not installed")
if push.available():
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives import hashes, serialization

GOOD_P256 = "BNcRdreALRFXTkOOUHK1EtK2wtaz5Ry4YfYCA_0QTpQtUbVlUls0VJXg7A8u-Ts1XbjhazAkj7I99e8QcYP7DkM"  # RFC 8291 sample
GOOD_AUTH = "BTBZMqHH6r4Tts7J_aSIgg"


def sub(ep, p=GOOD_P256, a=GOOD_AUTH):
    return {"endpoint": ep, "keys": {"p256dh": p, "auth": a}}


def _h(k, d):
    return hmac.new(k, d, hashlib.sha256).digest()


def decrypt(body, ua_priv, auth):
    """Independent RFC 8291 receiver-side decryptor."""
    salt, rs, idlen = body[:16], struct.unpack("!I", body[16:20])[0], body[20]
    as_pub = body[21:21 + idlen]
    ct = body[21 + idlen:]
    ua_pub = ua_priv.public_key().public_bytes(serialization.Encoding.X962,
                                               serialization.PublicFormat.UncompressedPoint)
    ecdh = ua_priv.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), as_pub))
    ikm = _h(_h(auth, ecdh), b"WebPush: info\x00" + ua_pub + as_pub + b"\x01")
    prk = _h(salt, ikm)
    cek = _h(prk, b"Content-Encoding: aes128gcm\x00\x01")[:16]
    nonce = _h(prk, b"Content-Encoding: nonce\x00\x01")[:12]
    pt = AESGCM(cek).decrypt(nonce, ct, None)
    assert pt.endswith(b"\x02") and rs == 4096
    return pt[:-1]


class Validation(unittest.TestCase):
    def test_accepts_known_services(self):
        for ep in ("https://fcm.googleapis.com/fcm/send/abc",
                   "https://updates.push.services.mozilla.com/wpush/v2/x",
                   "https://web.push.apple.com/QK1",
                   "https://wns2-par02p.notify.windows.com/w/?token=x",
                   "https://web.push.apple.com:443/x"):
            self.assertIsNotNone(push.validate(sub(ep)), ep)

    def test_rejects_bad_endpoints(self):
        for ep in ("http://fcm.googleapis.com/x", "https://evil.com/x", "https://fcm.googleapis.com.evil.com/x",
                   "https://user@fcm.googleapis.com/x", "https://fcm.googleapis.com/a@b",
                   "https://fcm.googleapis.com:8443/x", "https://notify.windows.com/x",
                   "https://evilnotify.windows.com/x", "https://127.0.0.1/x", "ftp://web.push.apple.com/x",
                   "https://fcm.googleapis.com/x y", "https://fcm.googleapis.com/" + "a" * 2000, "", None, 5):
            self.assertIsNone(push.validate(sub(ep)), ep)

    def test_rejects_bad_keys(self):
        ep = "https://fcm.googleapis.com/x"
        for p, a in ((GOOD_P256[:-2], GOOD_AUTH), (GOOD_P256, GOOD_AUTH + "AA"), ("!!!", GOOD_AUTH),
                     (GOOD_P256, ""), (None, GOOD_AUTH), ("A" * 87, GOOD_AUTH)):
            self.assertIsNone(push.validate(sub(ep, p, a)), (p, a))
        self.assertIsNone(push.validate({"endpoint": ep}))
        self.assertIsNone(push.validate("nope"))

    def test_store_limits_and_modes(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertFalse(push.add_subscription(d, sub("https://evil.com/x")))
            for i in range(8):
                self.assertTrue(push.add_subscription(d, sub("https://fcm.googleapis.com/%d" % i)))
            self.assertTrue(push.add_subscription(d, sub("https://fcm.googleapis.com/7")))  # dedupe
            p = os.path.join(d, "push.json")
            saved = json.loads(open(p, "rb").read())
            self.assertEqual([s["endpoint"][-1] for s in saved], list("34567"))
            self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o600)
            push.remove_all(d)
            self.assertFalse(os.path.exists(p))
            push.remove_all(d)  # idempotent

    def test_payload_truncation(self):
        p = json.loads(push.build_payload("T" * 100, "B" * 500, "x<y>z"))
        self.assertEqual((len(p["title"]), len(p["body"]), p["tag"]), (60, 120, "xyz"))

    def test_degrades_without_crypto(self):
        if push.available():
            self.skipTest("cryptography installed")
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(push.vapid_public_key(d), "")
            self.assertEqual(push.notify(d, "t", "b", "x"), 0)


@needs_crypto
class Crypto(unittest.TestCase):
    def test_key_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            k1 = push.vapid_public_key(d)
            raw = push.b64u_dec(k1)
            self.assertEqual((len(raw), raw[0]), (65, 4))
            self.assertEqual(push.vapid_public_key(d), k1)
            self.assertEqual(stat.S_IMODE(os.stat(os.path.join(d, "vapid.json")).st_mode), 0o600)

    def test_encrypt_layout_and_decrypt(self):
        ua = ec.generate_private_key(ec.SECP256R1())
        ua_pub = ua.public_key().public_bytes(serialization.Encoding.X962,
                                              serialization.PublicFormat.UncompressedPoint)
        auth = os.urandom(16)
        msg = push.build_payload("Kim", "hello", "chat-1")
        body = push.encrypt(msg, ua_pub, auth)
        self.assertEqual(struct.unpack("!I", body[16:20])[0], 4096)
        self.assertEqual(body[20], 65)
        self.assertEqual(body[21], 4)
        self.assertEqual(len(body), 16 + 4 + 1 + 65 + len(msg) + 1 + 16)
        self.assertEqual(decrypt(body, ua, auth), msg)

    def test_vapid_jwt(self):
        priv = ec.generate_private_key(ec.SECP256R1())
        hdr = push.vapid_header(priv, "https://fcm.googleapis.com/fcm/send/abc", now=1000)
        t = hdr.split("t=")[1].split(",")[0]
        h, c, s = t.split(".")
        claims = json.loads(push.b64u_dec(c))
        self.assertEqual(claims, {"aud": "https://fcm.googleapis.com", "exp": 1000 + 43200, "sub": "mailto:noreply@example.com"})
        self.assertEqual(json.loads(push.b64u_dec(h))["alg"], "ES256")
        sig = push.b64u_dec(s)
        priv.public_key().verify(encode_dss_signature(int.from_bytes(sig[:32], "big"), int.from_bytes(sig[32:], "big")),
                                 (h + "." + c).encode(), ec.ECDSA(hashes.SHA256()))

    def test_notify_drops_gone_subscriptions(self):
        ua = ec.generate_private_key(ec.SECP256R1())
        p = push.b64u(ua.public_key().public_bytes(serialization.Encoding.X962,
                                                   serialization.PublicFormat.UncompressedPoint))
        auth = os.urandom(16)
        codes = {"https://fcm.googleapis.com/ok": 201, "https://fcm.googleapis.com/gone": 410,
                 "https://fcm.googleapis.com/err": 500}
        seen = []
        orig = push._post
        push._post = lambda url, data, headers: (seen.append((url, data, headers)), codes[url])[1]
        try:
            with tempfile.TemporaryDirectory() as d:
                for ep in codes:
                    push.add_subscription(d, sub(ep, p, push.b64u(auth)))
                self.assertEqual(push.notify(d, "Kim", "hi", "t"), 1)
                left = [s["endpoint"] for s in json.loads(open(os.path.join(d, "push.json"), "rb").read())]
                self.assertEqual(sorted(left), ["https://fcm.googleapis.com/err", "https://fcm.googleapis.com/ok"])
        finally:
            push._post = orig
        url, data, headers = seen[0]
        self.assertEqual(headers["TTL"], "600")
        self.assertEqual(headers["Content-Encoding"], "aes128gcm")
        self.assertEqual(json.loads(decrypt(data, ua, auth)), {"title": "Kim", "body": "hi", "tag": "t"})


if __name__ == "__main__":
    unittest.main()
