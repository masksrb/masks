from __future__ import annotations

import base64
import contextlib
from typing import Any

import jwt
from jwt.algorithms import Algorithm

from .errors import InvalidToken

ALGORITHM = "ML-DSA-65"

try:
    from cryptography.exceptions import InvalidSignature, UnsupportedAlgorithm
    from cryptography.hazmat.primitives.asymmetric import mldsa

    mldsa.MLDSA65PrivateKey.generate()
    AVAILABLE = True
except (ImportError, UnsupportedAlgorithm):
    AVAILABLE = False


def unpadded(value: str) -> bytes:
    return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))


class MlDsa(Algorithm):
    def prepare_key(self, key: Any) -> Any:
        return key

    def sign(self, msg: bytes, key: Any) -> bytes:
        return bytes(key.sign(msg))

    def verify(self, msg: bytes, key: Any, sig: bytes) -> bool:
        try:
            key.verify(sig, msg)
        except (InvalidSignature, AttributeError, TypeError):
            return False

        return True

    @staticmethod
    def to_jwk(key_obj: Any, as_dict: bool = False) -> Any:
        raise NotImplementedError

    @staticmethod
    def from_jwk(jwk: Any) -> Any:
        return public_key(jwk)


def public_key(jwk: dict[str, Any]) -> Any:
    if not AVAILABLE or jwk.get("kty") != "AKP" or jwk.get("alg") != ALGORITHM:
        raise jwt.InvalidKeyError("that key is not an ML-DSA-65 key")

    try:
        return mldsa.MLDSA65PublicKey.from_public_bytes(unpadded(str(jwk.get("pub", ""))))
    except ValueError as error:
        raise jwt.InvalidKeyError("that key is not an ML-DSA-65 key") from error


def private_key(seed: bytes) -> Any:
    return mldsa.MLDSA65PrivateKey.from_seed_bytes(seed)


def verification_key(jwk: dict[str, Any], algorithm: str) -> Any:
    if algorithm == ALGORITHM or jwk.get("kty") == "AKP":
        return public_key(jwk)

    return jwt.PyJWK(jwk, algorithm=algorithm).key


def available(algorithm: object) -> None:
    if algorithm == ALGORITHM and not AVAILABLE:
        raise InvalidToken.of("algorithm_unavailable", algorithm)


if AVAILABLE:
    with contextlib.suppress(ValueError):
        jwt.register_algorithm(ALGORITHM, MlDsa())
