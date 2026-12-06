"""Create the Ed25519 signing key for the access documents.

Rules this file follows:

* The private key is written OUTSIDE the project tree, in the user's
  profile folder, so it can never be committed or copied with the code.
* The private key is never printed to the terminal and never appears in
  any response. Only the public key and its kid are printed.
* An existing key is never overwritten: rotation is a deliberate act.
* The public key is also written to a small text file, so it can be
  passed to the Flutter build with --dart-define.

Run once:

    python planner_make_keys.py
"""

from __future__ import annotations

import base64
import os
import sys
from pathlib import Path

PRODUCT = "planneryar"          # identity used inside signed documents
KEY_DIR = Path.home() / ".planner_keys"
PRIVATE_FILE = KEY_DIR / "access_signing.key"
PUBLIC_FILE = KEY_DIR / "access_public_key.txt"


def b64u(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def kid_of(public_raw: bytes) -> str:
    import hashlib

    return b64u(hashlib.sha256(public_raw).digest())[:22]


def main() -> int:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

    if PRIVATE_FILE.exists():
        print("KEY ALREADY EXISTS - nothing was changed.")
        print("private:", PRIVATE_FILE)
        if PUBLIC_FILE.exists():
            print("public :", PUBLIC_FILE.read_text(encoding="utf-8").strip())
        print()
        print("Rotating a key is deliberate: move the old file away first,")
        print("then register the old public key as 'rotated' so already")
        print("issued documents (especially permanent ones) stay valid.")
        return 2

    KEY_DIR.mkdir(parents=True, exist_ok=True)

    key = Ed25519PrivateKey.generate()
    private_raw = key.private_bytes(
        serialization.Encoding.Raw,
        serialization.PrivateFormat.Raw,
        serialization.NoEncryption(),
    )
    public_raw = key.public_key().public_bytes(
        serialization.Encoding.Raw,
        serialization.PublicFormat.Raw,
    )

    PRIVATE_FILE.write_text(b64u(private_raw), encoding="utf-8")
    try:
        os.chmod(PRIVATE_FILE, 0o600)
    except OSError:
        pass

    public_b64 = b64u(public_raw)
    kid = kid_of(public_raw)
    PUBLIC_FILE.write_text(public_b64 + "\n", encoding="utf-8")

    print("created:", PRIVATE_FILE, "(not shown, not printed)")
    print("public :", public_b64)
    print("kid    :", kid)
    print("product:", PRODUCT)
    print()
    print("The private key stays in that file. The service reads it from")
    print("there; it is never typed into a command line.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
