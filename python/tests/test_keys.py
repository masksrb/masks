from __future__ import annotations

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import ec

import masks


def test_a_new_key_is_p384_and_signs_with_es384() -> None:
    key = masks.Key.generate()
    token = key.sign("JWT", {"sub": "m"}, embed=False)

    assert (key.public_jwk()["crv"], key.public_jwk()["alg"]) == ("P-384", "ES384")
    assert jwt.get_unverified_header(token)["alg"] == "ES384"


def test_a_p256_key_made_before_still_loads_and_signs_with_es256() -> None:
    older = masks.Key(ec.generate_private_key(ec.SECP256R1()))
    loaded = masks.Key.from_jwk(older.to_jwk())

    assert (loaded.public_jwk()["crv"], loaded.algorithm) == ("P-256", "ES256")
    assert jwt.get_unverified_header(loaded.sign("JWT", {"sub": "m"}, embed=True))["alg"] == "ES256"


def test_another_curve_is_refused() -> None:
    with pytest.raises(ValueError, match="P-384 or P-256"):
        masks.Key(ec.generate_private_key(ec.SECP521R1()))
