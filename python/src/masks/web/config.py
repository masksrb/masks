from __future__ import annotations

import os
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass, field
from typing import Any, TypeAlias, TypeVar, cast

import httpx

from ..oidc import DELEGATE_SCOPE, Logout
from .actor import Actor, Privilege, privileges
from .credentials import Credentials, FileCredentials, StaticCredentials
from .sessions import LIFETIME, CookieSessions, SessionBackend
from .stores import AsyncStore, MemoryStore, Store

T = TypeVar("T")

DEFAULT_SCOPE = ("openid", "profile", "email", "offline_access")

Setting: TypeAlias = "T | Callable[[Any], T]"


def resolve(value: Setting[T], request: Any) -> T:
    if callable(value) and not isinstance(value, type):
        return value(request)

    return cast(T, value)


@dataclass
class Config:
    issuer: Setting[str] = ""
    secret: str | bytes | Sequence[str | bytes] = ""
    resource: Setting[str] = ""
    name: Setting[str] = "An app"
    scope: Sequence[str] = DEFAULT_SCOPE
    resource_scopes: Sequence[str] | Mapping[str, str] = ()
    privileges: Mapping[str, Any] = field(default_factory=dict)
    namespace: str = ""
    organization: Setting[str] = ""
    credentials: Setting[Credentials] | None = None
    sessions: SessionBackend | None = None
    store: Store | AsyncStore = field(default_factory=MemoryStore)
    session_lifetime: int = LIFETIME
    base_url: Setting[str] = ""
    prefix: str = "/auth"
    after_sign_in: str = "/"
    after_sign_out: str = "/"
    manages: str | Callable[[Actor], bool] | None = None
    logged_out: Callable[[Logout], None] | None = None
    delegation_redirect_uri: Setting[str] = ""
    allow_plain_http: bool = False
    cookie_secure: bool = True
    http: httpx.Client | None = None
    async_http: httpx.AsyncClient | None = None

    def __post_init__(self) -> None:
        self.prefix = "/" + self.prefix.strip("/") if self.prefix.strip("/") else ""
        self.known: dict[str, Privilege] = privileges(self.privileges)

        if not self.issuer:
            self.issuer = os.environ.get("MASKS_ISSUER", "")

        if not self.issuer:
            raise ValueError("masks: set MASKS_ISSUER, or pass issuer, to name the masks server")

        if not self.resource:
            self.resource = os.environ.get("MASKS_RESOURCE", "")

        if self.credentials is None:
            if callable(self.issuer):
                raise ValueError(
                    "masks: an issuer that follows the request needs credentials that keep each issuer's apart"
                )

            client_id = os.environ.get("MASKS_CLIENT_ID", "")
            self.credentials = (
                StaticCredentials(client_id, os.environ.get("MASKS_CLIENT_SECRET", ""))
                if client_id
                else FileCredentials()
            )

        if self.sessions is None:
            if not self.secret:
                self.secret = [part.strip() for part in os.environ.get("MASKS_SECRET", "").split(",") if part.strip()]

            if not self.secret:
                raise ValueError(
                    "masks: set MASKS_SECRET, or pass secret, to seal sessions "
                    "(at least 32 characters, such as the output of openssl rand -base64 32)"
                )

            self.sessions = CookieSessions(self.secret, lifetime=self.session_lifetime)

    @property
    def backend(self) -> SessionBackend:
        assert self.sessions is not None

        return self.sessions

    def scope_for(self, requested: str) -> list[str] | None:
        wanted = [scope for name in requested.split() if name in self.known for scope in self.known[name].scopes]

        if not wanted:
            return None

        return list(dict.fromkeys([*self.scope, *wanted]))

    def approved_scope(self) -> list[str]:
        asked = list(dict.fromkeys([*self.scope, *(scope for held in self.known.values() for scope in held.scopes)]))
        delegated = [DELEGATE_SCOPE] if self.delegation_redirect_uri else []

        if not self.namespace:
            return asked + delegated

        return [scope for scope in asked if not scope.startswith(self.namespace)] + [self.namespace, *delegated]

    def manager(self, actor: Actor) -> bool:
        if self.manages is None:
            return False

        if isinstance(self.manages, str):
            return actor.signed_in and actor.has_privilege(self.manages)

        return actor.signed_in and bool(self.manages(actor))
