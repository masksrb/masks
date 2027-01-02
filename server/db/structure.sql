SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: access_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.access_requests (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    client_id bigint NOT NULL,
    decided_by_id bigint,
    label character varying,
    granted_at timestamp(6) without time zone,
    declined_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.access_requests FORCE ROW LEVEL SECURITY;


--
-- Name: access_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.access_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: access_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.access_requests_id_seq OWNED BY public.access_requests.id;


--
-- Name: actors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.actors (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    nickname character varying,
    name character varying,
    email character varying,
    password_digest character varying,
    scopes text DEFAULT ''::text NOT NULL,
    otp_secret text,
    otp_enabled_at timestamp(6) without time zone,
    email_verified_at timestamp(6) without time zone,
    last_login_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    given_name character varying,
    family_name character varying,
    middle_name character varying,
    profile_url character varying,
    picture_url character varying,
    website_url character varying,
    gender character varying,
    birthdate character varying,
    zoneinfo character varying,
    locale character varying,
    backup_code_digests jsonb DEFAULT '[]'::jsonb NOT NULL,
    backup_codes_generated_at timestamp(6) without time zone,
    activated_at timestamp(6) without time zone,
    webauthn_id character varying,
    otp_last_step bigint,
    muted_notifications jsonb DEFAULT '[]'::jsonb NOT NULL,
    phone character varying,
    phone_verified_at timestamp(6) without time zone,
    signed_up_at timestamp(6) without time zone,
    pending_approval_at timestamp(6) without time zone,
    external_id character varying,
    suspended_at timestamp(6) without time zone,
    email_factor_at timestamp(6) without time zone,
    phone_factor_at timestamp(6) without time zone,
    last_active_at timestamp(6) without time zone,
    idle_warned_at timestamp(6) without time zone,
    suspension_reason character varying,
    recovery_requested_at timestamp(6) without time zone,
    profile_values jsonb DEFAULT '{}'::jsonb NOT NULL,
    uid_number bigint,
    gid_number bigint,
    home_directory character varying,
    login_shell character varying,
    CONSTRAINT actors_are_named CHECK (((nickname IS NOT NULL) OR (email IS NOT NULL)))
);

ALTER TABLE ONLY public.actors FORCE ROW LEVEL SECURITY;


--
-- Name: actors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.actors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: actors_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.actors_id_seq OWNED BY public.actors.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: authenticators; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.authenticators (
    id bigint NOT NULL,
    aaguid character varying NOT NULL,
    name character varying NOT NULL,
    source character varying NOT NULL,
    icon text,
    certification character varying,
    statuses jsonb DEFAULT '[]'::jsonb NOT NULL,
    compromised_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    attestation_roots jsonb DEFAULT '[]'::jsonb NOT NULL
);


--
-- Name: authenticators_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.authenticators_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: authenticators_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.authenticators_id_seq OWNED BY public.authenticators.id;


--
-- Name: avatars; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.avatars (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    content_type character varying NOT NULL,
    digest character varying NOT NULL,
    byte_size integer NOT NULL,
    data bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.avatars FORCE ROW LEVEL SECURITY;


--
-- Name: avatars_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.avatars_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: avatars_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.avatars_id_seq OWNED BY public.avatars.id;


--
-- Name: client_logos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.client_logos (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    client_id bigint NOT NULL,
    source_uri character varying NOT NULL,
    content_type character varying NOT NULL,
    digest character varying NOT NULL,
    byte_size integer NOT NULL,
    data bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.client_logos FORCE ROW LEVEL SECURITY;


--
-- Name: client_logos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.client_logos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: client_logos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.client_logos_id_seq OWNED BY public.client_logos.id;


--
-- Name: clients; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clients (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    client_id character varying NOT NULL,
    secret_digest character varying,
    name character varying NOT NULL,
    redirect_uris jsonb DEFAULT '[]'::jsonb NOT NULL,
    grant_types jsonb DEFAULT '["authorization_code"]'::jsonb NOT NULL,
    response_types jsonb DEFAULT '["code"]'::jsonb NOT NULL,
    resources jsonb DEFAULT '[]'::jsonb NOT NULL,
    allowed_scopes text DEFAULT ''::text NOT NULL,
    token_endpoint_auth_method character varying DEFAULT 'client_secret_basic'::character varying NOT NULL,
    application_type character varying DEFAULT 'web'::character varying NOT NULL,
    client_uri character varying,
    logo_uri character varying,
    tos_uri character varying,
    policy_uri character varying,
    dynamic boolean DEFAULT false NOT NULL,
    registration_token_digest character varying,
    secret_expires_at timestamp(6) without time zone,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    approved_at timestamp(6) without time zone,
    approved_by_id bigint,
    required_scopes text DEFAULT ''::text NOT NULL,
    post_logout_redirect_uris jsonb DEFAULT '[]'::jsonb NOT NULL,
    backchannel_logout_uri character varying,
    backchannel_logout_session_required boolean DEFAULT false NOT NULL,
    require_pushed_authorization_requests boolean DEFAULT false NOT NULL,
    subject_type character varying DEFAULT 'public'::character varying NOT NULL,
    sector_identifier_uri character varying,
    dpop_bound_access_tokens boolean DEFAULT false NOT NULL,
    sign_in_policy_id bigint,
    consent_required boolean DEFAULT true NOT NULL,
    jwks jsonb,
    jwks_uri character varying,
    require_signed_request_object boolean DEFAULT false NOT NULL,
    protocol character varying DEFAULT 'oidc'::character varying NOT NULL,
    saml_entity_id character varying,
    saml_certificate text,
    saml_name_id_format character varying,
    saml_requests_signed boolean DEFAULT false NOT NULL,
    saml_idp_initiated boolean DEFAULT false NOT NULL,
    saml_attributes jsonb DEFAULT '{}'::jsonb NOT NULL,
    logo_digest character varying,
    metadata_expires_at timestamp(6) without time zone,
    authorization_details_types jsonb DEFAULT '[]'::jsonb NOT NULL,
    authorization_details_schemas jsonb DEFAULT '{}'::jsonb NOT NULL,
    consent_lifetime integer,
    allowed_groups character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    access_token_lifetime integer,
    refresh_token_lifetime integer,
    saml_slo_url character varying,
    enrolled_by_id bigint,
    handshake_return_to character varying,
    refresh_token_absolute_lifetime integer,
    app_passwords boolean DEFAULT false NOT NULL,
    forward_auth_rules jsonb DEFAULT '[]'::jsonb NOT NULL,
    id_token_signed_response_alg character varying,
    secret_check character varying,
    access_token_signed_response_alg character varying,
    manage_roles character varying,
    released_fields jsonb DEFAULT '{}'::jsonb NOT NULL
);

ALTER TABLE ONLY public.clients FORCE ROW LEVEL SECURITY;


--
-- Name: clients_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.clients_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: clients_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.clients_id_seq OWNED BY public.clients.id;


--
-- Name: connections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.connections (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    provider_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    subject character varying NOT NULL,
    label character varying,
    connected_at timestamp(6) without time zone,
    revoked_at timestamp(6) without time zone,
    revoked_reason character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    email character varying,
    email_verified boolean DEFAULT false NOT NULL,
    signed_in_at timestamp(6) without time zone,
    access_token text,
    refresh_token text,
    access_token_expires_at timestamp(6) without time zone,
    delegated_scopes character varying,
    tokens_refreshed_at timestamp(6) without time zone,
    upstream_groups jsonb DEFAULT '[]'::jsonb NOT NULL
);

ALTER TABLE ONLY public.connections FORCE ROW LEVEL SECURITY;


--
-- Name: connections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.connections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: connections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.connections_id_seq OWNED BY public.connections.id;


--
-- Name: consents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.consents (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    client_id bigint NOT NULL,
    scopes text DEFAULT ''::text NOT NULL,
    audience jsonb DEFAULT '[]'::jsonb NOT NULL,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    authorization_details jsonb DEFAULT '[]'::jsonb NOT NULL,
    expires_at timestamp(6) without time zone
);

ALTER TABLE ONLY public.consents FORCE ROW LEVEL SECURITY;


--
-- Name: consents_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.consents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: consents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.consents_id_seq OWNED BY public.consents.id;


--
-- Name: delegations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delegations (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    client_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    connection_id bigint NOT NULL,
    scopes character varying DEFAULT ''::character varying NOT NULL,
    consented_at timestamp(6) without time zone NOT NULL,
    released_at timestamp(6) without time zone,
    revoked_at timestamp(6) without time zone,
    revoked_reason character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.delegations FORCE ROW LEVEL SECURITY;


--
-- Name: delegations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.delegations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: delegations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.delegations_id_seq OWNED BY public.delegations.id;


--
-- Name: device_factors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.device_factors (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    device_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    factor character varying NOT NULL,
    satisfied_at timestamp(6) without time zone NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.device_factors FORCE ROW LEVEL SECURITY;


--
-- Name: device_factors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.device_factors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: device_factors_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.device_factors_id_seq OWNED BY public.device_factors.id;


--
-- Name: devices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.devices (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    public_id character varying NOT NULL,
    version character varying NOT NULL,
    name character varying,
    user_agent character varying,
    ip_address character varying,
    last_seen_at timestamp(6) without time zone NOT NULL,
    blocked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.devices FORCE ROW LEVEL SECURITY;


--
-- Name: devices_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.devices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: devices_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.devices_id_seq OWNED BY public.devices.id;


--
-- Name: domain_claims; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.domain_claims (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    provider_id bigint,
    domain character varying NOT NULL,
    token character varying NOT NULL,
    verified_at timestamp(6) without time zone,
    checked_at timestamp(6) without time zone,
    missing_since timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.domain_claims FORCE ROW LEVEL SECURITY;


--
-- Name: domain_claims_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.domain_claims_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: domain_claims_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.domain_claims_id_seq OWNED BY public.domain_claims.id;


--
-- Name: event_streams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.event_streams (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    url character varying NOT NULL,
    secret text NOT NULL,
    actions jsonb DEFAULT '[]'::jsonb NOT NULL,
    last_delivered_at timestamp(6) without time zone,
    last_failure character varying,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    organization_id bigint
);

ALTER TABLE ONLY public.event_streams FORCE ROW LEVEL SECURITY;


--
-- Name: event_streams_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.event_streams_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: event_streams_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.event_streams_id_seq OWNED BY public.event_streams.id;


--
-- Name: events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.events (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint,
    by_id bigint,
    client_id bigint,
    device_id bigint,
    action character varying NOT NULL,
    ip_address character varying,
    user_agent character varying,
    details jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    organization_id bigint,
    by_client_id bigint
);

ALTER TABLE ONLY public.events FORCE ROW LEVEL SECURITY;


--
-- Name: events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.events_id_seq OWNED BY public.events.id;


--
-- Name: group_members; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_members (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    group_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    sourced_by character varying
);

ALTER TABLE ONLY public.group_members FORCE ROW LEVEL SECURITY;


--
-- Name: group_members_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_members_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_members_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_members_id_seq OWNED BY public.group_members.id;


--
-- Name: groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.groups (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    source character varying DEFAULT 'manual'::character varying NOT NULL,
    rule jsonb DEFAULT '[]'::jsonb NOT NULL,
    provider_id bigint,
    upstream_group character varying,
    parent_labels jsonb DEFAULT '[]'::jsonb NOT NULL,
    refreshed_at timestamp(6) without time zone,
    gid_number bigint
);

ALTER TABLE ONLY public.groups FORCE ROW LEVEL SECURITY;


--
-- Name: groups_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.groups_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: groups_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.groups_id_seq OWNED BY public.groups.id;


--
-- Name: health_checks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_checks (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    name character varying NOT NULL,
    status character varying NOT NULL,
    summary character varying NOT NULL,
    details jsonb DEFAULT '{}'::jsonb NOT NULL,
    checked_at timestamp(6) without time zone NOT NULL,
    changed_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.health_checks FORCE ROW LEVEL SECURITY;


--
-- Name: health_checks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.health_checks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: health_checks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.health_checks_id_seq OWNED BY public.health_checks.id;


--
-- Name: mail_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mail_templates (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    kind character varying NOT NULL,
    subject character varying,
    message text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.mail_templates FORCE ROW LEVEL SECURITY;


--
-- Name: mail_templates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mail_templates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mail_templates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mail_templates_id_seq OWNED BY public.mail_templates.id;


--
-- Name: memberships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.memberships (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    organization_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    invited_by_id bigint,
    role character varying NOT NULL,
    provisioned boolean DEFAULT false NOT NULL,
    pending boolean DEFAULT false NOT NULL,
    invited_as character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    invited_at timestamp(6) without time zone,
    external_id character varying
);

ALTER TABLE ONLY public.memberships FORCE ROW LEVEL SECURITY;


--
-- Name: memberships_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.memberships_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: memberships_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.memberships_id_seq OWNED BY public.memberships.id;


--
-- Name: namespaces; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.namespaces (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    client_id bigint,
    name character varying NOT NULL,
    resource character varying NOT NULL,
    claimed_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.namespaces FORCE ROW LEVEL SECURITY;


--
-- Name: namespaces_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.namespaces_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: namespaces_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.namespaces_id_seq OWNED BY public.namespaces.id;


--
-- Name: organizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organizations (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    roles jsonb DEFAULT '[]'::jsonb NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    sign_in_policy_id bigint
);

ALTER TABLE ONLY public.organizations FORCE ROW LEVEL SECURITY;


--
-- Name: organizations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.organizations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: organizations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.organizations_id_seq OWNED BY public.organizations.id;


--
-- Name: passkeys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.passkeys (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    name character varying,
    external_id character varying NOT NULL,
    public_key text NOT NULL,
    sign_count bigint DEFAULT 0 NOT NULL,
    aaguid character varying,
    discoverable boolean DEFAULT false NOT NULL,
    user_verified boolean DEFAULT false NOT NULL,
    last_used_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    attested boolean DEFAULT false NOT NULL
);

ALTER TABLE ONLY public.passkeys FORCE ROW LEVEL SECURITY;


--
-- Name: passkeys_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.passkeys_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: passkeys_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.passkeys_id_seq OWNED BY public.passkeys.id;


--
-- Name: posix_ids; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.posix_ids (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint,
    group_id bigint,
    kind character varying NOT NULL,
    number bigint NOT NULL,
    allocated boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.posix_ids FORCE ROW LEVEL SECURITY;


--
-- Name: posix_ids_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.posix_ids_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: posix_ids_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.posix_ids_id_seq OWNED BY public.posix_ids.id;


--
-- Name: profile_fields; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profile_fields (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    description character varying,
    multiple boolean DEFAULT false NOT NULL,
    self_service boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.profile_fields FORCE ROW LEVEL SECURITY;


--
-- Name: profile_fields_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.profile_fields_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: profile_fields_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.profile_fields_id_seq OWNED BY public.profile_fields.id;


--
-- Name: providers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.providers (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    authorization_url character varying,
    token_url character varying,
    userinfo_url character varying,
    client_id character varying,
    client_secret text,
    scopes text DEFAULT ''::text NOT NULL,
    authorize_params jsonb DEFAULT '{}'::jsonb NOT NULL,
    subject_claim character varying DEFAULT 'sub'::character varying NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    issuer character varying,
    jwks_uri character varying,
    jwks jsonb DEFAULT '{}'::jsonb NOT NULL,
    jwks_fetched_at timestamp(6) without time zone,
    email_domains text DEFAULT ''::text NOT NULL,
    signup_scopes text DEFAULT ''::text NOT NULL,
    role character varying DEFAULT 'credential'::character varying NOT NULL,
    trusts_email boolean DEFAULT false NOT NULL,
    protocol character varying DEFAULT 'oidc'::character varying NOT NULL,
    preset character varying,
    claims jsonb DEFAULT '{}'::jsonb NOT NULL,
    emails_url character varying,
    token_auth_method character varying DEFAULT 'client_secret_post'::character varying NOT NULL,
    response_mode character varying,
    team_id character varying,
    key_id character varying,
    private_key text,
    idp_entity_id character varying,
    idp_sso_url character varying,
    idp_certificates text,
    metadata_url character varying,
    metadata_fetched_at timestamp(6) without time zone,
    name_id_format character varying,
    delegates boolean DEFAULT false NOT NULL,
    delegated_scopes character varying DEFAULT ''::character varying NOT NULL,
    delegation_params jsonb DEFAULT '{}'::jsonb NOT NULL,
    resource_url character varying,
    registration_url character varying,
    registered_at timestamp(6) without time zone,
    organization_id bigint,
    role_claim character varying,
    role_map jsonb DEFAULT '{}'::jsonb NOT NULL,
    unmapped_role character varying,
    receives_signals boolean DEFAULT false NOT NULL
);

ALTER TABLE ONLY public.providers FORCE ROW LEVEL SECURITY;


--
-- Name: providers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.providers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: providers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.providers_id_seq OWNED BY public.providers.id;


--
-- Name: released_nicknames; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.released_nicknames (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint,
    nickname character varying NOT NULL,
    released_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.released_nicknames FORCE ROW LEVEL SECURITY;


--
-- Name: released_nicknames_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.released_nicknames_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: released_nicknames_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.released_nicknames_id_seq OWNED BY public.released_nicknames.id;


--
-- Name: replays; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.replays (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    kind character varying NOT NULL,
    digest character varying NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.replays FORCE ROW LEVEL SECURITY;


--
-- Name: replays_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.replays_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: replays_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.replays_id_seq OWNED BY public.replays.id;


--
-- Name: saml_participations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.saml_participations (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    session_id bigint NOT NULL,
    client_id bigint NOT NULL,
    name_id character varying NOT NULL,
    name_id_format character varying NOT NULL,
    session_index character varying NOT NULL,
    notified_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.saml_participations FORCE ROW LEVEL SECURITY;


--
-- Name: saml_participations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.saml_participations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: saml_participations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.saml_participations_id_seq OWNED BY public.saml_participations.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: senders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.senders (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    service character varying NOT NULL,
    kind character varying NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    settings jsonb DEFAULT '{}'::jsonb NOT NULL,
    secrets text,
    "primary" boolean DEFAULT false NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.senders FORCE ROW LEVEL SECURITY;


--
-- Name: senders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.senders_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: senders_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.senders_id_seq OWNED BY public.senders.id;


--
-- Name: sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sessions (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    digest character varying NOT NULL,
    user_agent character varying,
    ip_address character varying,
    authenticated_at timestamp(6) without time zone NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    revoked_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    amr jsonb DEFAULT '[]'::jsonb NOT NULL,
    device_id bigint,
    device_version character varying,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    origin character varying,
    last_seen_at timestamp(6) without time zone,
    idle_timeout integer,
    bounded boolean DEFAULT false NOT NULL,
    first_factor character varying,
    provider_id bigint,
    second_factor_skipped boolean DEFAULT false NOT NULL,
    passkey_id bigint,
    longest_idle integer DEFAULT 0 NOT NULL
);

ALTER TABLE ONLY public.sessions FORCE ROW LEVEL SECURITY;


--
-- Name: sessions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sessions_id_seq OWNED BY public.sessions.id;


--
-- Name: sign_in_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sign_in_policies (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    name character varying NOT NULL,
    signup boolean DEFAULT false NOT NULL,
    nickname character varying DEFAULT 'optional'::character varying NOT NULL,
    email character varying DEFAULT 'required'::character varying NOT NULL,
    email_verified boolean DEFAULT false NOT NULL,
    phone character varying DEFAULT 'off'::character varying NOT NULL,
    phone_verified boolean DEFAULT false NOT NULL,
    password_minimum integer DEFAULT 8 NOT NULL,
    refuse_common_passwords boolean DEFAULT true NOT NULL,
    first_factors jsonb DEFAULT '["password", "passkey", "provider"]'::jsonb NOT NULL,
    second_factors jsonb DEFAULT '["otp", "passkey", "backup_codes"]'::jsonb NOT NULL,
    second_factor_required boolean DEFAULT false NOT NULL,
    email_domains jsonb DEFAULT '[]'::jsonb NOT NULL,
    providers jsonb,
    confirmation character varying DEFAULT 'none'::character varying NOT NULL,
    hidden boolean DEFAULT false NOT NULL,
    signup_scopes text,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    apps_require_second_factor boolean DEFAULT false NOT NULL,
    session_lifetime integer,
    session_idle_timeout integer,
    refuse_breached_passwords boolean DEFAULT false NOT NULL,
    risk_step_up_at integer,
    risk_refuse_at integer,
    proof_of_work integer DEFAULT 17 NOT NULL,
    password_required boolean DEFAULT false NOT NULL,
    captcha character varying DEFAULT 'off'::character varying NOT NULL,
    passkey_attestation boolean DEFAULT false NOT NULL,
    passkey_models jsonb DEFAULT '[]'::jsonb NOT NULL,
    refuse_compromised_passkeys boolean DEFAULT false NOT NULL,
    accepts jsonb DEFAULT '["session"]'::jsonb NOT NULL
);

ALTER TABLE ONLY public.sign_in_policies FORCE ROW LEVEL SECURITY;


--
-- Name: sign_in_policies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sign_in_policies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sign_in_policies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sign_in_policies_id_seq OWNED BY public.sign_in_policies.id;


--
-- Name: signal_streams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.signal_streams (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    client_id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    issuer character varying NOT NULL,
    endpoint_url character varying NOT NULL,
    authorization_header text,
    events_requested jsonb DEFAULT '[]'::jsonb NOT NULL,
    status character varying DEFAULT 'enabled'::character varying NOT NULL,
    status_reason character varying,
    description character varying,
    last_delivered_at timestamp(6) without time zone,
    last_failure character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.signal_streams FORCE ROW LEVEL SECURITY;


--
-- Name: signal_streams_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.signal_streams_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: signal_streams_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.signal_streams_id_seq OWNED BY public.signal_streams.id;


--
-- Name: signing_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.signing_keys (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    kid character varying NOT NULL,
    algorithm character varying DEFAULT 'RS256'::character varying NOT NULL,
    private_pem text NOT NULL,
    public_jwk jsonb NOT NULL,
    activated_at timestamp(6) without time zone,
    retired_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    certificate_pem text
);

ALTER TABLE ONLY public.signing_keys FORCE ROW LEVEL SECURITY;


--
-- Name: signing_keys_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.signing_keys_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: signing_keys_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.signing_keys_id_seq OWNED BY public.signing_keys.id;


--
-- Name: solid_cache_entries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_cache_entries (
    id bigint NOT NULL,
    key bytea NOT NULL,
    value bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    key_hash bigint NOT NULL,
    byte_size integer NOT NULL
);


--
-- Name: solid_cache_entries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_cache_entries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_cache_entries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_cache_entries_id_seq OWNED BY public.solid_cache_entries.id;


--
-- Name: solid_queue_batch_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_batch_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    batch_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_batch_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_batch_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_batch_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_batch_executions_id_seq OWNED BY public.solid_queue_batch_executions.id;


--
-- Name: solid_queue_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_batches (
    id bigint NOT NULL,
    active_job_batch_id character varying,
    description character varying,
    on_finish text,
    on_success text,
    on_failure text,
    metadata text,
    total_jobs integer DEFAULT 0 NOT NULL,
    completed_jobs integer DEFAULT 0 NOT NULL,
    failed_jobs integer DEFAULT 0 NOT NULL,
    enqueued_at timestamp(6) without time zone,
    finished_at timestamp(6) without time zone,
    failed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_batches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_batches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_batches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_batches_id_seq OWNED BY public.solid_queue_batches.id;


--
-- Name: solid_queue_blocked_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_blocked_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    concurrency_key character varying NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_blocked_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_blocked_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_blocked_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_blocked_executions_id_seq OWNED BY public.solid_queue_blocked_executions.id;


--
-- Name: solid_queue_claimed_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_claimed_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    process_id bigint,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_claimed_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_claimed_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_claimed_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_claimed_executions_id_seq OWNED BY public.solid_queue_claimed_executions.id;


--
-- Name: solid_queue_failed_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_failed_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    error text,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_failed_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_failed_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_failed_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_failed_executions_id_seq OWNED BY public.solid_queue_failed_executions.id;


--
-- Name: solid_queue_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_jobs (
    id bigint NOT NULL,
    queue_name character varying NOT NULL,
    class_name character varying NOT NULL,
    arguments text,
    priority integer DEFAULT 0 NOT NULL,
    active_job_id character varying,
    scheduled_at timestamp(6) without time zone,
    finished_at timestamp(6) without time zone,
    concurrency_key character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    batch_id bigint
);


--
-- Name: solid_queue_jobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_jobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_jobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_jobs_id_seq OWNED BY public.solid_queue_jobs.id;


--
-- Name: solid_queue_pauses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_pauses (
    id bigint NOT NULL,
    queue_name character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_pauses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_pauses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_pauses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_pauses_id_seq OWNED BY public.solid_queue_pauses.id;


--
-- Name: solid_queue_processes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_processes (
    id bigint NOT NULL,
    kind character varying NOT NULL,
    last_heartbeat_at timestamp(6) without time zone NOT NULL,
    supervisor_id bigint,
    pid integer NOT NULL,
    hostname character varying,
    metadata text,
    created_at timestamp(6) without time zone NOT NULL,
    name character varying NOT NULL
);


--
-- Name: solid_queue_processes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_processes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_processes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_processes_id_seq OWNED BY public.solid_queue_processes.id;


--
-- Name: solid_queue_ready_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_ready_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_ready_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_ready_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_ready_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_ready_executions_id_seq OWNED BY public.solid_queue_ready_executions.id;


--
-- Name: solid_queue_recurring_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_recurring_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    task_key character varying NOT NULL,
    run_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_recurring_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_recurring_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_recurring_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_recurring_executions_id_seq OWNED BY public.solid_queue_recurring_executions.id;


--
-- Name: solid_queue_recurring_tasks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_recurring_tasks (
    id bigint NOT NULL,
    key character varying NOT NULL,
    schedule character varying NOT NULL,
    command character varying(2048),
    class_name character varying,
    arguments text,
    queue_name character varying,
    priority integer DEFAULT 0,
    static boolean DEFAULT true NOT NULL,
    description text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_recurring_tasks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_recurring_tasks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_recurring_tasks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_recurring_tasks_id_seq OWNED BY public.solid_queue_recurring_tasks.id;


--
-- Name: solid_queue_scheduled_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_scheduled_executions (
    id bigint NOT NULL,
    job_id bigint NOT NULL,
    queue_name character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    scheduled_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_scheduled_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_scheduled_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_scheduled_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_scheduled_executions_id_seq OWNED BY public.solid_queue_scheduled_executions.id;


--
-- Name: solid_queue_semaphores; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.solid_queue_semaphores (
    id bigint NOT NULL,
    key character varying NOT NULL,
    value integer DEFAULT 1 NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: solid_queue_semaphores_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.solid_queue_semaphores_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: solid_queue_semaphores_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.solid_queue_semaphores_id_seq OWNED BY public.solid_queue_semaphores.id;


--
-- Name: ssh_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ssh_keys (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    name character varying NOT NULL,
    public_key text NOT NULL,
    fingerprint character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.ssh_keys FORCE ROW LEVEL SECURITY;


--
-- Name: ssh_keys_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ssh_keys_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ssh_keys_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ssh_keys_id_seq OWNED BY public.ssh_keys.id;


--
-- Name: subjects; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.subjects (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor_id bigint NOT NULL,
    sector character varying NOT NULL,
    sub character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.subjects FORCE ROW LEVEL SECURITY;


--
-- Name: subjects_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.subjects_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: subjects_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.subjects_id_seq OWNED BY public.subjects.id;


--
-- Name: tenant_logos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenant_logos (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    content_type character varying NOT NULL,
    digest character varying NOT NULL,
    byte_size integer NOT NULL,
    data bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.tenant_logos FORCE ROW LEVEL SECURITY;


--
-- Name: tenant_logos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tenant_logos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tenant_logos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tenant_logos_id_seq OWNED BY public.tenant_logos.id;


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id bigint NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    subdomain character varying NOT NULL,
    name character varying NOT NULL,
    settings jsonb DEFAULT '{}'::jsonb NOT NULL,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    dynamic_client_scopes text,
    pairwise_salt text,
    named_by character varying,
    dynamic_registration character varying,
    browsers_only boolean DEFAULT false NOT NULL,
    blocked_agents text,
    sign_in_policy_id bigint,
    setup_token text,
    suspend_after integer,
    delete_after integer,
    event_retention_days integer,
    risky_networks text,
    custom_host character varying,
    logo_digest character varying,
    accent_color character varying,
    key_rotation_days integer DEFAULT 90,
    keys_derived_at timestamp(6) without time zone,
    invitation_lifetime integer DEFAULT 604800 NOT NULL,
    organization_invitation_lifetime integer DEFAULT 1209600 NOT NULL,
    password_reset_lifetime integer DEFAULT 1800 NOT NULL,
    email_verification_lifetime integer DEFAULT 172800 NOT NULL,
    pinned_origin character varying,
    pkce_required boolean DEFAULT true NOT NULL,
    signing_algorithm character varying DEFAULT 'RS256'::character varying NOT NULL,
    captcha_service character varying,
    captcha_site_key character varying,
    captcha_secret text,
    background_color character varying
);


--
-- Name: tenants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tenants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tenants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tenants_id_seq OWNED BY public.tenants.id;


--
-- Name: tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tokens (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    kind character varying NOT NULL,
    actor_id bigint,
    client_id bigint,
    parent_id bigint,
    digest character varying NOT NULL,
    scopes text DEFAULT ''::text NOT NULL,
    audience jsonb DEFAULT '[]'::jsonb NOT NULL,
    redirect_uri character varying,
    nonce character varying,
    code_challenge character varying,
    code_challenge_method character varying,
    expires_at timestamp(6) without time zone NOT NULL,
    consumed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    authenticated_at timestamp(6) without time zone,
    requested_claims jsonb,
    payload jsonb,
    device_id bigint,
    session_id bigint,
    user_code_digest character varying,
    jkt character varying,
    organization_id bigint,
    authorization_details jsonb,
    root_id bigint
);

ALTER TABLE ONLY public.tokens FORCE ROW LEVEL SECURITY;


--
-- Name: tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tokens_id_seq OWNED BY public.tokens.id;


--
-- Name: access_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests ALTER COLUMN id SET DEFAULT nextval('public.access_requests_id_seq'::regclass);


--
-- Name: actors id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.actors ALTER COLUMN id SET DEFAULT nextval('public.actors_id_seq'::regclass);


--
-- Name: authenticators id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authenticators ALTER COLUMN id SET DEFAULT nextval('public.authenticators_id_seq'::regclass);


--
-- Name: avatars id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.avatars ALTER COLUMN id SET DEFAULT nextval('public.avatars_id_seq'::regclass);


--
-- Name: client_logos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_logos ALTER COLUMN id SET DEFAULT nextval('public.client_logos_id_seq'::regclass);


--
-- Name: clients id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients ALTER COLUMN id SET DEFAULT nextval('public.clients_id_seq'::regclass);


--
-- Name: connections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.connections ALTER COLUMN id SET DEFAULT nextval('public.connections_id_seq'::regclass);


--
-- Name: consents id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consents ALTER COLUMN id SET DEFAULT nextval('public.consents_id_seq'::regclass);


--
-- Name: delegations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations ALTER COLUMN id SET DEFAULT nextval('public.delegations_id_seq'::regclass);


--
-- Name: device_factors id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_factors ALTER COLUMN id SET DEFAULT nextval('public.device_factors_id_seq'::regclass);


--
-- Name: devices id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices ALTER COLUMN id SET DEFAULT nextval('public.devices_id_seq'::regclass);


--
-- Name: domain_claims id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_claims ALTER COLUMN id SET DEFAULT nextval('public.domain_claims_id_seq'::regclass);


--
-- Name: event_streams id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_streams ALTER COLUMN id SET DEFAULT nextval('public.event_streams_id_seq'::regclass);


--
-- Name: events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events ALTER COLUMN id SET DEFAULT nextval('public.events_id_seq'::regclass);


--
-- Name: group_members id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_members ALTER COLUMN id SET DEFAULT nextval('public.group_members_id_seq'::regclass);


--
-- Name: groups id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups ALTER COLUMN id SET DEFAULT nextval('public.groups_id_seq'::regclass);


--
-- Name: health_checks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_checks ALTER COLUMN id SET DEFAULT nextval('public.health_checks_id_seq'::regclass);


--
-- Name: mail_templates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mail_templates ALTER COLUMN id SET DEFAULT nextval('public.mail_templates_id_seq'::regclass);


--
-- Name: memberships id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships ALTER COLUMN id SET DEFAULT nextval('public.memberships_id_seq'::regclass);


--
-- Name: namespaces id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.namespaces ALTER COLUMN id SET DEFAULT nextval('public.namespaces_id_seq'::regclass);


--
-- Name: organizations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations ALTER COLUMN id SET DEFAULT nextval('public.organizations_id_seq'::regclass);


--
-- Name: passkeys id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passkeys ALTER COLUMN id SET DEFAULT nextval('public.passkeys_id_seq'::regclass);


--
-- Name: posix_ids id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posix_ids ALTER COLUMN id SET DEFAULT nextval('public.posix_ids_id_seq'::regclass);


--
-- Name: profile_fields id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profile_fields ALTER COLUMN id SET DEFAULT nextval('public.profile_fields_id_seq'::regclass);


--
-- Name: providers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.providers ALTER COLUMN id SET DEFAULT nextval('public.providers_id_seq'::regclass);


--
-- Name: released_nicknames id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.released_nicknames ALTER COLUMN id SET DEFAULT nextval('public.released_nicknames_id_seq'::regclass);


--
-- Name: replays id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.replays ALTER COLUMN id SET DEFAULT nextval('public.replays_id_seq'::regclass);


--
-- Name: saml_participations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saml_participations ALTER COLUMN id SET DEFAULT nextval('public.saml_participations_id_seq'::regclass);


--
-- Name: senders id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.senders ALTER COLUMN id SET DEFAULT nextval('public.senders_id_seq'::regclass);


--
-- Name: sessions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions ALTER COLUMN id SET DEFAULT nextval('public.sessions_id_seq'::regclass);


--
-- Name: sign_in_policies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sign_in_policies ALTER COLUMN id SET DEFAULT nextval('public.sign_in_policies_id_seq'::regclass);


--
-- Name: signal_streams id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signal_streams ALTER COLUMN id SET DEFAULT nextval('public.signal_streams_id_seq'::regclass);


--
-- Name: signing_keys id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signing_keys ALTER COLUMN id SET DEFAULT nextval('public.signing_keys_id_seq'::regclass);


--
-- Name: solid_cache_entries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_cache_entries ALTER COLUMN id SET DEFAULT nextval('public.solid_cache_entries_id_seq'::regclass);


--
-- Name: solid_queue_batch_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_batch_executions_id_seq'::regclass);


--
-- Name: solid_queue_batches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batches ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_batches_id_seq'::regclass);


--
-- Name: solid_queue_blocked_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_blocked_executions_id_seq'::regclass);


--
-- Name: solid_queue_claimed_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_claimed_executions_id_seq'::regclass);


--
-- Name: solid_queue_failed_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_failed_executions_id_seq'::regclass);


--
-- Name: solid_queue_jobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_jobs ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_jobs_id_seq'::regclass);


--
-- Name: solid_queue_pauses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_pauses ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_pauses_id_seq'::regclass);


--
-- Name: solid_queue_processes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_processes ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_processes_id_seq'::regclass);


--
-- Name: solid_queue_ready_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_ready_executions_id_seq'::regclass);


--
-- Name: solid_queue_recurring_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_recurring_executions_id_seq'::regclass);


--
-- Name: solid_queue_recurring_tasks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_tasks ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_recurring_tasks_id_seq'::regclass);


--
-- Name: solid_queue_scheduled_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_scheduled_executions_id_seq'::regclass);


--
-- Name: solid_queue_semaphores id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_semaphores ALTER COLUMN id SET DEFAULT nextval('public.solid_queue_semaphores_id_seq'::regclass);


--
-- Name: ssh_keys id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ssh_keys ALTER COLUMN id SET DEFAULT nextval('public.ssh_keys_id_seq'::regclass);


--
-- Name: subjects id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subjects ALTER COLUMN id SET DEFAULT nextval('public.subjects_id_seq'::regclass);


--
-- Name: tenant_logos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_logos ALTER COLUMN id SET DEFAULT nextval('public.tenant_logos_id_seq'::regclass);


--
-- Name: tenants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants ALTER COLUMN id SET DEFAULT nextval('public.tenants_id_seq'::regclass);


--
-- Name: tokens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens ALTER COLUMN id SET DEFAULT nextval('public.tokens_id_seq'::regclass);


--
-- Name: access_requests access_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests
    ADD CONSTRAINT access_requests_pkey PRIMARY KEY (id);


--
-- Name: actors actors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.actors
    ADD CONSTRAINT actors_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: authenticators authenticators_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.authenticators
    ADD CONSTRAINT authenticators_pkey PRIMARY KEY (id);


--
-- Name: avatars avatars_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.avatars
    ADD CONSTRAINT avatars_pkey PRIMARY KEY (id);


--
-- Name: client_logos client_logos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_logos
    ADD CONSTRAINT client_logos_pkey PRIMARY KEY (id);


--
-- Name: clients clients_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients
    ADD CONSTRAINT clients_pkey PRIMARY KEY (id);


--
-- Name: connections connections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.connections
    ADD CONSTRAINT connections_pkey PRIMARY KEY (id);


--
-- Name: consents consents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consents
    ADD CONSTRAINT consents_pkey PRIMARY KEY (id);


--
-- Name: delegations delegations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations
    ADD CONSTRAINT delegations_pkey PRIMARY KEY (id);


--
-- Name: device_factors device_factors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_factors
    ADD CONSTRAINT device_factors_pkey PRIMARY KEY (id);


--
-- Name: devices devices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_pkey PRIMARY KEY (id);


--
-- Name: domain_claims domain_claims_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_claims
    ADD CONSTRAINT domain_claims_pkey PRIMARY KEY (id);


--
-- Name: event_streams event_streams_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_streams
    ADD CONSTRAINT event_streams_pkey PRIMARY KEY (id);


--
-- Name: events events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT events_pkey PRIMARY KEY (id);


--
-- Name: group_members group_members_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_members
    ADD CONSTRAINT group_members_pkey PRIMARY KEY (id);


--
-- Name: groups groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups
    ADD CONSTRAINT groups_pkey PRIMARY KEY (id);


--
-- Name: health_checks health_checks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_checks
    ADD CONSTRAINT health_checks_pkey PRIMARY KEY (id);


--
-- Name: mail_templates mail_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mail_templates
    ADD CONSTRAINT mail_templates_pkey PRIMARY KEY (id);


--
-- Name: memberships memberships_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_pkey PRIMARY KEY (id);


--
-- Name: namespaces namespaces_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.namespaces
    ADD CONSTRAINT namespaces_pkey PRIMARY KEY (id);


--
-- Name: organizations organizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_pkey PRIMARY KEY (id);


--
-- Name: passkeys passkeys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passkeys
    ADD CONSTRAINT passkeys_pkey PRIMARY KEY (id);


--
-- Name: posix_ids posix_ids_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posix_ids
    ADD CONSTRAINT posix_ids_pkey PRIMARY KEY (id);


--
-- Name: profile_fields profile_fields_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profile_fields
    ADD CONSTRAINT profile_fields_pkey PRIMARY KEY (id);


--
-- Name: providers providers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.providers
    ADD CONSTRAINT providers_pkey PRIMARY KEY (id);


--
-- Name: released_nicknames released_nicknames_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.released_nicknames
    ADD CONSTRAINT released_nicknames_pkey PRIMARY KEY (id);


--
-- Name: replays replays_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.replays
    ADD CONSTRAINT replays_pkey PRIMARY KEY (id);


--
-- Name: saml_participations saml_participations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saml_participations
    ADD CONSTRAINT saml_participations_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: senders senders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.senders
    ADD CONSTRAINT senders_pkey PRIMARY KEY (id);


--
-- Name: sessions sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_pkey PRIMARY KEY (id);


--
-- Name: sign_in_policies sign_in_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sign_in_policies
    ADD CONSTRAINT sign_in_policies_pkey PRIMARY KEY (id);


--
-- Name: signal_streams signal_streams_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signal_streams
    ADD CONSTRAINT signal_streams_pkey PRIMARY KEY (id);


--
-- Name: signing_keys signing_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signing_keys
    ADD CONSTRAINT signing_keys_pkey PRIMARY KEY (id);


--
-- Name: solid_cache_entries solid_cache_entries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_cache_entries
    ADD CONSTRAINT solid_cache_entries_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_batch_executions solid_queue_batch_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT solid_queue_batch_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_batches solid_queue_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batches
    ADD CONSTRAINT solid_queue_batches_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_blocked_executions solid_queue_blocked_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions
    ADD CONSTRAINT solid_queue_blocked_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_claimed_executions solid_queue_claimed_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions
    ADD CONSTRAINT solid_queue_claimed_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_failed_executions solid_queue_failed_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions
    ADD CONSTRAINT solid_queue_failed_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_jobs solid_queue_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_jobs
    ADD CONSTRAINT solid_queue_jobs_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_pauses solid_queue_pauses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_pauses
    ADD CONSTRAINT solid_queue_pauses_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_processes solid_queue_processes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_processes
    ADD CONSTRAINT solid_queue_processes_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_ready_executions solid_queue_ready_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions
    ADD CONSTRAINT solid_queue_ready_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_recurring_executions solid_queue_recurring_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions
    ADD CONSTRAINT solid_queue_recurring_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_recurring_tasks solid_queue_recurring_tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_tasks
    ADD CONSTRAINT solid_queue_recurring_tasks_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_scheduled_executions solid_queue_scheduled_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions
    ADD CONSTRAINT solid_queue_scheduled_executions_pkey PRIMARY KEY (id);


--
-- Name: solid_queue_semaphores solid_queue_semaphores_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_semaphores
    ADD CONSTRAINT solid_queue_semaphores_pkey PRIMARY KEY (id);


--
-- Name: ssh_keys ssh_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ssh_keys
    ADD CONSTRAINT ssh_keys_pkey PRIMARY KEY (id);


--
-- Name: subjects subjects_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subjects
    ADD CONSTRAINT subjects_pkey PRIMARY KEY (id);


--
-- Name: tenant_logos tenant_logos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_logos
    ADD CONSTRAINT tenant_logos_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: tokens tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT tokens_pkey PRIMARY KEY (id);


--
-- Name: index_access_requests_on_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_access_requests_on_created_at ON public.access_requests USING btree (created_at);


--
-- Name: index_access_requests_on_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_access_requests_on_open ON public.access_requests USING btree (tenant_id, actor_id, client_id) WHERE ((granted_at IS NULL) AND (declined_at IS NULL));


--
-- Name: index_access_requests_on_tenant_id_and_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_access_requests_on_tenant_id_and_client_id ON public.access_requests USING btree (tenant_id, client_id);


--
-- Name: index_actors_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_actors_on_tenant_id ON public.actors USING btree (tenant_id);


--
-- Name: index_actors_on_tenant_id_and_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_tenant_id_and_email ON public.actors USING btree (tenant_id, email);


--
-- Name: index_actors_on_tenant_id_and_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_tenant_id_and_external_id ON public.actors USING btree (tenant_id, external_id) WHERE (external_id IS NOT NULL);


--
-- Name: index_actors_on_tenant_id_and_nickname; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_tenant_id_and_nickname ON public.actors USING btree (tenant_id, nickname);


--
-- Name: index_actors_on_tenant_id_and_pending_approval_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_actors_on_tenant_id_and_pending_approval_at ON public.actors USING btree (tenant_id, pending_approval_at) WHERE (pending_approval_at IS NOT NULL);


--
-- Name: index_actors_on_tenant_id_and_phone; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_tenant_id_and_phone ON public.actors USING btree (tenant_id, phone) WHERE (phone IS NOT NULL);


--
-- Name: index_actors_on_tenant_id_and_recovery_requested_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_actors_on_tenant_id_and_recovery_requested_at ON public.actors USING btree (tenant_id, recovery_requested_at) WHERE (recovery_requested_at IS NOT NULL);


--
-- Name: index_actors_on_tenant_id_and_uid_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_tenant_id_and_uid_number ON public.actors USING btree (tenant_id, uid_number);


--
-- Name: index_actors_on_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_actors_on_uuid ON public.actors USING btree (uuid);


--
-- Name: index_authenticators_on_aaguid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_authenticators_on_aaguid ON public.authenticators USING btree (aaguid);


--
-- Name: index_avatars_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_avatars_on_actor_id ON public.avatars USING btree (actor_id);


--
-- Name: index_avatars_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_avatars_on_tenant_id ON public.avatars USING btree (tenant_id);


--
-- Name: index_avatars_on_tenant_id_and_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_avatars_on_tenant_id_and_actor_id ON public.avatars USING btree (tenant_id, actor_id);


--
-- Name: index_client_logos_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_client_logos_on_client_id ON public.client_logos USING btree (client_id);


--
-- Name: index_client_logos_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_client_logos_on_tenant_id ON public.client_logos USING btree (tenant_id);


--
-- Name: index_client_logos_on_tenant_id_and_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_client_logos_on_tenant_id_and_client_id ON public.client_logos USING btree (tenant_id, client_id);


--
-- Name: index_clients_on_approved_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_clients_on_approved_by_id ON public.clients USING btree (approved_by_id);


--
-- Name: index_clients_on_enrolled_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_clients_on_enrolled_by_id ON public.clients USING btree (enrolled_by_id);


--
-- Name: index_clients_on_registration_token_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_clients_on_registration_token_digest ON public.clients USING btree (registration_token_digest);


--
-- Name: index_clients_on_sign_in_policy_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_clients_on_sign_in_policy_id ON public.clients USING btree (sign_in_policy_id);


--
-- Name: index_clients_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_clients_on_tenant_id ON public.clients USING btree (tenant_id);


--
-- Name: index_clients_on_tenant_id_and_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_clients_on_tenant_id_and_client_id ON public.clients USING btree (tenant_id, client_id);


--
-- Name: index_clients_on_tenant_id_and_saml_entity_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_clients_on_tenant_id_and_saml_entity_id ON public.clients USING btree (tenant_id, saml_entity_id) WHERE (saml_entity_id IS NOT NULL);


--
-- Name: index_connections_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_connections_on_actor_id ON public.connections USING btree (actor_id);


--
-- Name: index_connections_on_provider_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_connections_on_provider_id ON public.connections USING btree (provider_id);


--
-- Name: index_connections_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_connections_on_tenant_id ON public.connections USING btree (tenant_id);


--
-- Name: index_connections_on_tenant_id_and_provider_id_and_subject; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_connections_on_tenant_id_and_provider_id_and_subject ON public.connections USING btree (tenant_id, provider_id, subject);


--
-- Name: index_connections_on_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_connections_on_uuid ON public.connections USING btree (uuid);


--
-- Name: index_consents_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_consents_on_actor_id ON public.consents USING btree (actor_id);


--
-- Name: index_consents_on_actor_id_and_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_consents_on_actor_id_and_client_id ON public.consents USING btree (actor_id, client_id);


--
-- Name: index_consents_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_consents_on_client_id ON public.consents USING btree (client_id);


--
-- Name: index_consents_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_consents_on_tenant_id ON public.consents USING btree (tenant_id);


--
-- Name: index_delegations_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_delegations_on_actor_id ON public.delegations USING btree (actor_id);


--
-- Name: index_delegations_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_delegations_on_client_id ON public.delegations USING btree (client_id);


--
-- Name: index_delegations_on_connection_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_delegations_on_connection_id ON public.delegations USING btree (connection_id);


--
-- Name: index_delegations_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_delegations_on_tenant_id ON public.delegations USING btree (tenant_id);


--
-- Name: index_delegations_on_tenant_id_and_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_delegations_on_tenant_id_and_uuid ON public.delegations USING btree (tenant_id, uuid);


--
-- Name: index_delegations_one_live; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_delegations_one_live ON public.delegations USING btree (client_id, actor_id, connection_id) WHERE (revoked_at IS NULL);


--
-- Name: index_device_factors_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_device_factors_on_actor_id ON public.device_factors USING btree (actor_id);


--
-- Name: index_device_factors_on_device_and_actor_and_factor; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_device_factors_on_device_and_actor_and_factor ON public.device_factors USING btree (device_id, actor_id, factor);


--
-- Name: index_device_factors_on_device_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_device_factors_on_device_id ON public.device_factors USING btree (device_id);


--
-- Name: index_device_factors_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_device_factors_on_tenant_id ON public.device_factors USING btree (tenant_id);


--
-- Name: index_devices_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_devices_on_tenant_id ON public.devices USING btree (tenant_id);


--
-- Name: index_devices_on_tenant_id_and_last_seen_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_devices_on_tenant_id_and_last_seen_at ON public.devices USING btree (tenant_id, last_seen_at);


--
-- Name: index_devices_on_tenant_id_and_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_devices_on_tenant_id_and_public_id ON public.devices USING btree (tenant_id, public_id);


--
-- Name: index_domain_claims_on_provider_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_domain_claims_on_provider_id ON public.domain_claims USING btree (provider_id);


--
-- Name: index_domain_claims_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_domain_claims_on_tenant_id ON public.domain_claims USING btree (tenant_id);


--
-- Name: index_domain_claims_on_tenant_id_and_domain; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_domain_claims_on_tenant_id_and_domain ON public.domain_claims USING btree (tenant_id, domain);


--
-- Name: index_domain_claims_verified_once; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_domain_claims_verified_once ON public.domain_claims USING btree (domain) WHERE (verified_at IS NOT NULL);


--
-- Name: index_event_streams_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_event_streams_on_organization_id ON public.event_streams USING btree (organization_id);


--
-- Name: index_event_streams_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_event_streams_on_tenant_id ON public.event_streams USING btree (tenant_id);


--
-- Name: index_event_streams_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_event_streams_on_tenant_id_and_key ON public.event_streams USING btree (tenant_id, key);


--
-- Name: index_events_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_actor_id ON public.events USING btree (actor_id);


--
-- Name: index_events_on_by_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_by_client_id ON public.events USING btree (by_client_id);


--
-- Name: index_events_on_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_by_id ON public.events USING btree (by_id);


--
-- Name: index_events_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_client_id ON public.events USING btree (client_id);


--
-- Name: index_events_on_device_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_device_id ON public.events USING btree (device_id);


--
-- Name: index_events_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_tenant_id ON public.events USING btree (tenant_id);


--
-- Name: index_events_on_tenant_id_and_action_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_tenant_id_and_action_and_created_at ON public.events USING btree (tenant_id, action, created_at);


--
-- Name: index_events_on_tenant_id_and_actor_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_tenant_id_and_actor_id_and_created_at ON public.events USING btree (tenant_id, actor_id, created_at);


--
-- Name: index_events_on_tenant_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_tenant_id_and_created_at ON public.events USING btree (tenant_id, created_at);


--
-- Name: index_events_on_tenant_id_and_organization_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_events_on_tenant_id_and_organization_id_and_created_at ON public.events USING btree (tenant_id, organization_id, created_at);


--
-- Name: index_group_members_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_group_members_on_actor_id ON public.group_members USING btree (actor_id);


--
-- Name: index_group_members_on_group_id_and_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_group_members_on_group_id_and_actor_id ON public.group_members USING btree (group_id, actor_id);


--
-- Name: index_groups_on_provider_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_groups_on_provider_id ON public.groups USING btree (provider_id);


--
-- Name: index_groups_on_tenant_id_and_gid_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_groups_on_tenant_id_and_gid_number ON public.groups USING btree (tenant_id, gid_number);


--
-- Name: index_groups_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_groups_on_tenant_id_and_key ON public.groups USING btree (tenant_id, key);


--
-- Name: index_groups_on_tenant_id_and_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_groups_on_tenant_id_and_source ON public.groups USING btree (tenant_id, source);


--
-- Name: index_health_checks_on_tenant_id_and_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_health_checks_on_tenant_id_and_name ON public.health_checks USING btree (tenant_id, name);


--
-- Name: index_mail_templates_on_tenant_id_and_kind; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_mail_templates_on_tenant_id_and_kind ON public.mail_templates USING btree (tenant_id, kind);


--
-- Name: index_memberships_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_actor_id ON public.memberships USING btree (actor_id);


--
-- Name: index_memberships_on_invited_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_invited_by_id ON public.memberships USING btree (invited_by_id);


--
-- Name: index_memberships_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_organization_id ON public.memberships USING btree (organization_id);


--
-- Name: index_memberships_on_organization_id_and_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_memberships_on_organization_id_and_actor_id ON public.memberships USING btree (organization_id, actor_id);


--
-- Name: index_memberships_on_organization_id_and_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_memberships_on_organization_id_and_external_id ON public.memberships USING btree (organization_id, external_id) WHERE (external_id IS NOT NULL);


--
-- Name: index_memberships_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_tenant_id ON public.memberships USING btree (tenant_id);


--
-- Name: index_namespaces_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_namespaces_on_client_id ON public.namespaces USING btree (client_id);


--
-- Name: index_namespaces_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_namespaces_on_tenant_id ON public.namespaces USING btree (tenant_id);


--
-- Name: index_namespaces_on_tenant_id_and_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_namespaces_on_tenant_id_and_name ON public.namespaces USING btree (tenant_id, name);


--
-- Name: index_namespaces_on_tenant_id_and_resource; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_namespaces_on_tenant_id_and_resource ON public.namespaces USING btree (tenant_id, resource);


--
-- Name: index_organizations_on_sign_in_policy_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_organizations_on_sign_in_policy_id ON public.organizations USING btree (sign_in_policy_id);


--
-- Name: index_organizations_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_organizations_on_tenant_id ON public.organizations USING btree (tenant_id);


--
-- Name: index_organizations_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_organizations_on_tenant_id_and_key ON public.organizations USING btree (tenant_id, key);


--
-- Name: index_organizations_on_tenant_id_and_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_organizations_on_tenant_id_and_uuid ON public.organizations USING btree (tenant_id, uuid);


--
-- Name: index_passkeys_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_passkeys_on_actor_id ON public.passkeys USING btree (actor_id);


--
-- Name: index_passkeys_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_passkeys_on_tenant_id ON public.passkeys USING btree (tenant_id);


--
-- Name: index_passkeys_on_tenant_id_and_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_passkeys_on_tenant_id_and_external_id ON public.passkeys USING btree (tenant_id, external_id);


--
-- Name: index_posix_ids_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_posix_ids_on_actor_id ON public.posix_ids USING btree (actor_id);


--
-- Name: index_posix_ids_on_group_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_posix_ids_on_group_id ON public.posix_ids USING btree (group_id);


--
-- Name: index_posix_ids_on_tenant_id_and_kind_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_posix_ids_on_tenant_id_and_kind_and_number ON public.posix_ids USING btree (tenant_id, kind, number);


--
-- Name: index_profile_fields_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_profile_fields_on_tenant_id_and_key ON public.profile_fields USING btree (tenant_id, key);


--
-- Name: index_providers_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_providers_on_organization_id ON public.providers USING btree (organization_id);


--
-- Name: index_providers_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_providers_on_tenant_id ON public.providers USING btree (tenant_id);


--
-- Name: index_providers_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_providers_on_tenant_id_and_key ON public.providers USING btree (tenant_id, key);


--
-- Name: index_released_nicknames_on_released_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_released_nicknames_on_released_at ON public.released_nicknames USING btree (released_at);


--
-- Name: index_released_nicknames_on_tenant_id_and_nickname; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_released_nicknames_on_tenant_id_and_nickname ON public.released_nicknames USING btree (tenant_id, nickname);


--
-- Name: index_replays_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_replays_on_expires_at ON public.replays USING btree (expires_at);


--
-- Name: index_replays_on_tenant_id_and_kind_and_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_replays_on_tenant_id_and_kind_and_digest ON public.replays USING btree (tenant_id, kind, digest);


--
-- Name: index_saml_participations_on_client_id_and_name_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_saml_participations_on_client_id_and_name_id ON public.saml_participations USING btree (client_id, name_id);


--
-- Name: index_saml_participations_on_session_id_and_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_saml_participations_on_session_id_and_client_id ON public.saml_participations USING btree (session_id, client_id);


--
-- Name: index_saml_participations_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_saml_participations_on_tenant_id ON public.saml_participations USING btree (tenant_id);


--
-- Name: index_senders_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_senders_on_tenant_id ON public.senders USING btree (tenant_id);


--
-- Name: index_senders_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_senders_on_tenant_id_and_key ON public.senders USING btree (tenant_id, key);


--
-- Name: index_senders_one_primary_per_kind; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_senders_one_primary_per_kind ON public.senders USING btree (tenant_id, kind) WHERE ("primary" AND (archived_at IS NULL));


--
-- Name: index_sessions_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_actor_id ON public.sessions USING btree (actor_id);


--
-- Name: index_sessions_on_device_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_device_id ON public.sessions USING btree (device_id);


--
-- Name: index_sessions_on_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_sessions_on_digest ON public.sessions USING btree (digest);


--
-- Name: index_sessions_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_tenant_id ON public.sessions USING btree (tenant_id);


--
-- Name: index_sessions_on_tenant_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_tenant_id_and_created_at ON public.sessions USING btree (tenant_id, created_at);


--
-- Name: index_sessions_on_tenant_id_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_tenant_id_and_expires_at ON public.sessions USING btree (tenant_id, expires_at);


--
-- Name: index_sessions_on_tenant_id_and_revoked_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sessions_on_tenant_id_and_revoked_at ON public.sessions USING btree (tenant_id, revoked_at) WHERE (revoked_at IS NOT NULL);


--
-- Name: index_sessions_on_tenant_id_and_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_sessions_on_tenant_id_and_uuid ON public.sessions USING btree (tenant_id, uuid);


--
-- Name: index_sign_in_policies_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_sign_in_policies_on_tenant_id ON public.sign_in_policies USING btree (tenant_id);


--
-- Name: index_sign_in_policies_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_sign_in_policies_on_tenant_id_and_key ON public.sign_in_policies USING btree (tenant_id, key);


--
-- Name: index_signal_streams_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_signal_streams_on_client_id ON public.signal_streams USING btree (client_id);


--
-- Name: index_signal_streams_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_signal_streams_on_tenant_id ON public.signal_streams USING btree (tenant_id);


--
-- Name: index_signal_streams_on_tenant_id_and_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_signal_streams_on_tenant_id_and_uuid ON public.signal_streams USING btree (tenant_id, uuid);


--
-- Name: index_signing_keys_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_signing_keys_on_tenant_id ON public.signing_keys USING btree (tenant_id);


--
-- Name: index_signing_keys_on_tenant_id_and_activated_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_signing_keys_on_tenant_id_and_activated_at ON public.signing_keys USING btree (tenant_id, activated_at);


--
-- Name: index_signing_keys_on_tenant_id_and_kid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_signing_keys_on_tenant_id_and_kid ON public.signing_keys USING btree (tenant_id, kid);


--
-- Name: index_signing_keys_on_tenant_id_and_retired_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_signing_keys_on_tenant_id_and_retired_at ON public.signing_keys USING btree (tenant_id, retired_at) WHERE (retired_at IS NOT NULL);


--
-- Name: index_solid_cache_entries_on_byte_size; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_cache_entries_on_byte_size ON public.solid_cache_entries USING btree (byte_size);


--
-- Name: index_solid_cache_entries_on_key_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_cache_entries_on_key_hash ON public.solid_cache_entries USING btree (key_hash);


--
-- Name: index_solid_cache_entries_on_key_hash_and_byte_size; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_cache_entries_on_key_hash_and_byte_size ON public.solid_cache_entries USING btree (key_hash, byte_size);


--
-- Name: index_solid_queue_batch_executions_on_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_batch_executions_on_batch_id ON public.solid_queue_batch_executions USING btree (batch_id);


--
-- Name: index_solid_queue_batch_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_batch_executions_on_job_id ON public.solid_queue_batch_executions USING btree (job_id);


--
-- Name: index_solid_queue_batches_on_active_job_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_batches_on_active_job_batch_id ON public.solid_queue_batches USING btree (active_job_batch_id);


--
-- Name: index_solid_queue_batches_on_finished_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_batches_on_finished_at ON public.solid_queue_batches USING btree (finished_at);


--
-- Name: index_solid_queue_blocked_executions_for_maintenance; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_blocked_executions_for_maintenance ON public.solid_queue_blocked_executions USING btree (expires_at, concurrency_key);


--
-- Name: index_solid_queue_blocked_executions_for_release; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_blocked_executions_for_release ON public.solid_queue_blocked_executions USING btree (concurrency_key, priority, job_id);


--
-- Name: index_solid_queue_blocked_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_blocked_executions_on_job_id ON public.solid_queue_blocked_executions USING btree (job_id);


--
-- Name: index_solid_queue_claimed_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_claimed_executions_on_job_id ON public.solid_queue_claimed_executions USING btree (job_id);


--
-- Name: index_solid_queue_claimed_executions_on_process_id_and_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_claimed_executions_on_process_id_and_job_id ON public.solid_queue_claimed_executions USING btree (process_id, job_id);


--
-- Name: index_solid_queue_dispatch_all; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_dispatch_all ON public.solid_queue_scheduled_executions USING btree (scheduled_at, priority, job_id);


--
-- Name: index_solid_queue_failed_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_failed_executions_on_job_id ON public.solid_queue_failed_executions USING btree (job_id);


--
-- Name: index_solid_queue_jobs_for_alerting; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_for_alerting ON public.solid_queue_jobs USING btree (scheduled_at, finished_at);


--
-- Name: index_solid_queue_jobs_for_filtering; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_for_filtering ON public.solid_queue_jobs USING btree (queue_name, finished_at);


--
-- Name: index_solid_queue_jobs_on_active_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_active_job_id ON public.solid_queue_jobs USING btree (active_job_id);


--
-- Name: index_solid_queue_jobs_on_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_batch_id ON public.solid_queue_jobs USING btree (batch_id);


--
-- Name: index_solid_queue_jobs_on_class_name; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_class_name ON public.solid_queue_jobs USING btree (class_name);


--
-- Name: index_solid_queue_jobs_on_finished_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_jobs_on_finished_at ON public.solid_queue_jobs USING btree (finished_at);


--
-- Name: index_solid_queue_pauses_on_queue_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_pauses_on_queue_name ON public.solid_queue_pauses USING btree (queue_name);


--
-- Name: index_solid_queue_poll_all; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_poll_all ON public.solid_queue_ready_executions USING btree (priority, job_id);


--
-- Name: index_solid_queue_poll_by_queue; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_poll_by_queue ON public.solid_queue_ready_executions USING btree (queue_name, priority, job_id);


--
-- Name: index_solid_queue_processes_on_last_heartbeat_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_processes_on_last_heartbeat_at ON public.solid_queue_processes USING btree (last_heartbeat_at);


--
-- Name: index_solid_queue_processes_on_name_and_supervisor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_processes_on_name_and_supervisor_id ON public.solid_queue_processes USING btree (name, supervisor_id);


--
-- Name: index_solid_queue_processes_on_supervisor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_processes_on_supervisor_id ON public.solid_queue_processes USING btree (supervisor_id);


--
-- Name: index_solid_queue_ready_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_ready_executions_on_job_id ON public.solid_queue_ready_executions USING btree (job_id);


--
-- Name: index_solid_queue_recurring_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_executions_on_job_id ON public.solid_queue_recurring_executions USING btree (job_id);


--
-- Name: index_solid_queue_recurring_executions_on_task_key_and_run_at; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_executions_on_task_key_and_run_at ON public.solid_queue_recurring_executions USING btree (task_key, run_at);


--
-- Name: index_solid_queue_recurring_tasks_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_recurring_tasks_on_key ON public.solid_queue_recurring_tasks USING btree (key);


--
-- Name: index_solid_queue_recurring_tasks_on_static; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_recurring_tasks_on_static ON public.solid_queue_recurring_tasks USING btree (static);


--
-- Name: index_solid_queue_scheduled_executions_on_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_scheduled_executions_on_job_id ON public.solid_queue_scheduled_executions USING btree (job_id);


--
-- Name: index_solid_queue_semaphores_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_semaphores_on_expires_at ON public.solid_queue_semaphores USING btree (expires_at);


--
-- Name: index_solid_queue_semaphores_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_solid_queue_semaphores_on_key ON public.solid_queue_semaphores USING btree (key);


--
-- Name: index_solid_queue_semaphores_on_key_and_value; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_solid_queue_semaphores_on_key_and_value ON public.solid_queue_semaphores USING btree (key, value);


--
-- Name: index_ssh_keys_on_tenant_id_and_actor_id_and_fingerprint; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_ssh_keys_on_tenant_id_and_actor_id_and_fingerprint ON public.ssh_keys USING btree (tenant_id, actor_id, fingerprint);


--
-- Name: index_subjects_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_subjects_on_actor_id ON public.subjects USING btree (actor_id);


--
-- Name: index_subjects_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_subjects_on_tenant_id ON public.subjects USING btree (tenant_id);


--
-- Name: index_subjects_on_tenant_id_and_actor_id_and_sector; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_subjects_on_tenant_id_and_actor_id_and_sector ON public.subjects USING btree (tenant_id, actor_id, sector);


--
-- Name: index_subjects_on_tenant_id_and_sub; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_subjects_on_tenant_id_and_sub ON public.subjects USING btree (tenant_id, sub);


--
-- Name: index_tenant_logos_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenant_logos_on_tenant_id ON public.tenant_logos USING btree (tenant_id);


--
-- Name: index_tenants_on_custom_host; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_custom_host ON public.tenants USING btree (custom_host) WHERE (custom_host IS NOT NULL);


--
-- Name: index_tenants_on_sign_in_policy_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tenants_on_sign_in_policy_id ON public.tenants USING btree (sign_in_policy_id);


--
-- Name: index_tenants_on_subdomain; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_subdomain ON public.tenants USING btree (subdomain);


--
-- Name: index_tenants_on_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_uuid ON public.tenants USING btree (uuid);


--
-- Name: index_tokens_on_actor_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_actor_id ON public.tokens USING btree (actor_id);


--
-- Name: index_tokens_on_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_client_id ON public.tokens USING btree (client_id);


--
-- Name: index_tokens_on_device_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_device_id ON public.tokens USING btree (device_id);


--
-- Name: index_tokens_on_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tokens_on_digest ON public.tokens USING btree (digest);


--
-- Name: index_tokens_on_organization_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_organization_id ON public.tokens USING btree (organization_id);


--
-- Name: index_tokens_on_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_parent_id ON public.tokens USING btree (parent_id);


--
-- Name: index_tokens_on_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_session_id ON public.tokens USING btree (session_id);


--
-- Name: index_tokens_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_tenant_id ON public.tokens USING btree (tenant_id);


--
-- Name: index_tokens_on_tenant_id_and_ended_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_tenant_id_and_ended_at ON public.tokens USING btree (tenant_id, LEAST(consumed_at, expires_at));


--
-- Name: index_tokens_on_tenant_id_and_kind_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_tenant_id_and_kind_and_created_at ON public.tokens USING btree (tenant_id, kind, created_at);


--
-- Name: index_tokens_on_tenant_id_and_kind_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_tenant_id_and_kind_and_expires_at ON public.tokens USING btree (tenant_id, kind, expires_at);


--
-- Name: index_tokens_on_tenant_id_and_root_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tokens_on_tenant_id_and_root_id ON public.tokens USING btree (tenant_id, root_id);


--
-- Name: index_tokens_on_tenant_id_and_user_code_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tokens_on_tenant_id_and_user_code_digest ON public.tokens USING btree (tenant_id, user_code_digest) WHERE (user_code_digest IS NOT NULL);


--
-- Name: memberships fk_rails_04be6539e4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_04be6539e4 FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE CASCADE;


--
-- Name: ssh_keys fk_rails_04fe86b80e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ssh_keys
    ADD CONSTRAINT fk_rails_04fe86b80e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: actors fk_rails_06ef63a7f5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.actors
    ADD CONSTRAINT fk_rails_06ef63a7f5 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: clients fk_rails_090b323511; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients
    ADD CONSTRAINT fk_rails_090b323511 FOREIGN KEY (enrolled_by_id) REFERENCES public.clients(id) ON DELETE SET NULL;


--
-- Name: consents fk_rails_0cc92e64df; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consents
    ADD CONSTRAINT fk_rails_0cc92e64df FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: groups fk_rails_10a68598b1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups
    ADD CONSTRAINT fk_rails_10a68598b1 FOREIGN KEY (provider_id) REFERENCES public.providers(id) ON DELETE SET NULL;


--
-- Name: saml_participations fk_rails_1150dad782; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saml_participations
    ADD CONSTRAINT fk_rails_1150dad782 FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE CASCADE;


--
-- Name: groups fk_rails_13822f50e5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups
    ADD CONSTRAINT fk_rails_13822f50e5 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: tenants fk_rails_15dcd25064; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT fk_rails_15dcd25064 FOREIGN KEY (sign_in_policy_id) REFERENCES public.sign_in_policies(id) ON DELETE SET NULL;


--
-- Name: events fk_rails_163b5130b5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_163b5130b5 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE SET NULL;


--
-- Name: tokens fk_rails_16bf6d7922; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_16bf6d7922 FOREIGN KEY (parent_id) REFERENCES public.tokens(id);


--
-- Name: clients fk_rails_1a30f4383b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients
    ADD CONSTRAINT fk_rails_1a30f4383b FOREIGN KEY (approved_by_id) REFERENCES public.actors(id);


--
-- Name: avatars fk_rails_1ba249dc92; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.avatars
    ADD CONSTRAINT fk_rails_1ba249dc92 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: sign_in_policies fk_rails_1d5b06a975; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sign_in_policies
    ADD CONSTRAINT fk_rails_1d5b06a975 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: access_requests fk_rails_210c259420; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests
    ADD CONSTRAINT fk_rails_210c259420 FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE CASCADE;


--
-- Name: client_logos fk_rails_2831eaaaa0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_logos
    ADD CONSTRAINT fk_rails_2831eaaaa0 FOREIGN KEY (client_id) REFERENCES public.clients(id);


--
-- Name: signal_streams fk_rails_2933f6a583; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signal_streams
    ADD CONSTRAINT fk_rails_2933f6a583 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: events fk_rails_2c515e778f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_2c515e778f FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: ssh_keys fk_rails_2e075c6242; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ssh_keys
    ADD CONSTRAINT fk_rails_2e075c6242 FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE CASCADE;


--
-- Name: solid_queue_recurring_executions fk_rails_318a5533ed; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_recurring_executions
    ADD CONSTRAINT fk_rails_318a5533ed FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: event_streams fk_rails_31dc8c70b4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_streams
    ADD CONSTRAINT fk_rails_31dc8c70b4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: solid_queue_failed_executions fk_rails_39bbc7a631; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_failed_executions
    ADD CONSTRAINT fk_rails_39bbc7a631 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: tenant_logos fk_rails_3a738f53d0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenant_logos
    ADD CONSTRAINT fk_rails_3a738f53d0 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: tokens fk_rails_3bbe3ff1e4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_3bbe3ff1e4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: device_factors fk_rails_3f98713d06; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_factors
    ADD CONSTRAINT fk_rails_3f98713d06 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: connections fk_rails_4234ab53d1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.connections
    ADD CONSTRAINT fk_rails_4234ab53d1 FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: memberships fk_rails_42a6d48371; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_42a6d48371 FOREIGN KEY (invited_by_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: saml_participations fk_rails_44298aee09; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saml_participations
    ADD CONSTRAINT fk_rails_44298aee09 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: clients fk_rails_4904dbddb8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients
    ADD CONSTRAINT fk_rails_4904dbddb8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: sessions fk_rails_4cc5d929b0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_rails_4cc5d929b0 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: solid_queue_blocked_executions fk_rails_4cd34e2228; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_blocked_executions
    ADD CONSTRAINT fk_rails_4cd34e2228 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: device_factors fk_rails_4ed392263f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_factors
    ADD CONSTRAINT fk_rails_4ed392263f FOREIGN KEY (device_id) REFERENCES public.devices(id);


--
-- Name: namespaces fk_rails_55d81b81ab; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.namespaces
    ADD CONSTRAINT fk_rails_55d81b81ab FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE SET NULL;


--
-- Name: delegations fk_rails_59ff52706f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations
    ADD CONSTRAINT fk_rails_59ff52706f FOREIGN KEY (client_id) REFERENCES public.clients(id);


--
-- Name: connections fk_rails_6314b09676; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.connections
    ADD CONSTRAINT fk_rails_6314b09676 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: memberships fk_rails_64267aab58; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_64267aab58 FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: sessions fk_rails_6473050c7b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_rails_6473050c7b FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: mail_templates fk_rails_653f1a86d5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mail_templates
    ADD CONSTRAINT fk_rails_653f1a86d5 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: consents fk_rails_657cd4331e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consents
    ADD CONSTRAINT fk_rails_657cd4331e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: events fk_rails_6844d4946c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_6844d4946c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: events fk_rails_6a6456eb31; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_6a6456eb31 FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- Name: posix_ids fk_rails_6aed5b1681; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posix_ids
    ADD CONSTRAINT fk_rails_6aed5b1681 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: organizations fk_rails_6d6848ad54; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT fk_rails_6d6848ad54 FOREIGN KEY (sign_in_policy_id) REFERENCES public.sign_in_policies(id) ON DELETE SET NULL;


--
-- Name: access_requests fk_rails_6ec98a445a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests
    ADD CONSTRAINT fk_rails_6ec98a445a FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE CASCADE;


--
-- Name: delegations fk_rails_72cabb0bd2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations
    ADD CONSTRAINT fk_rails_72cabb0bd2 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: tokens fk_rails_759b47e63a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_759b47e63a FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: device_factors fk_rails_75a75fd1e0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_factors
    ADD CONSTRAINT fk_rails_75a75fd1e0 FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: namespaces fk_rails_78573ee4be; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.namespaces
    ADD CONSTRAINT fk_rails_78573ee4be FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: passkeys fk_rails_79adc8e12d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passkeys
    ADD CONSTRAINT fk_rails_79adc8e12d FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: solid_queue_batch_executions fk_rails_7c5e073422; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT fk_rails_7c5e073422 FOREIGN KEY (batch_id) REFERENCES public.solid_queue_batches(id) ON DELETE CASCADE;


--
-- Name: solid_queue_ready_executions fk_rails_81fcbd66af; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_ready_executions
    ADD CONSTRAINT fk_rails_81fcbd66af FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: domain_claims fk_rails_8235dc7eee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_claims
    ADD CONSTRAINT fk_rails_8235dc7eee FOREIGN KEY (provider_id) REFERENCES public.providers(id) ON DELETE SET NULL;


--
-- Name: delegations fk_rails_82d8dbeda6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations
    ADD CONSTRAINT fk_rails_82d8dbeda6 FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: profile_fields fk_rails_837627e94f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profile_fields
    ADD CONSTRAINT fk_rails_837627e94f FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: tokens fk_rails_86c4a10c3c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_86c4a10c3c FOREIGN KEY (client_id) REFERENCES public.clients(id);


--
-- Name: signal_streams fk_rails_941ca3d422; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signal_streams
    ADD CONSTRAINT fk_rails_941ca3d422 FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE CASCADE;


--
-- Name: events fk_rails_96944fe3ef; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_96944fe3ef FOREIGN KEY (by_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: solid_queue_claimed_executions fk_rails_9cfe4d4944; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_claimed_executions
    ADD CONSTRAINT fk_rails_9cfe4d4944 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: released_nicknames fk_rails_a1be058614; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.released_nicknames
    ADD CONSTRAINT fk_rails_a1be058614 FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: connections fk_rails_a26555371d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.connections
    ADD CONSTRAINT fk_rails_a26555371d FOREIGN KEY (provider_id) REFERENCES public.providers(id);


--
-- Name: senders fk_rails_a63d408d03; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.senders
    ADD CONSTRAINT fk_rails_a63d408d03 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: clients fk_rails_a7782c61a4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clients
    ADD CONSTRAINT fk_rails_a7782c61a4 FOREIGN KEY (sign_in_policy_id) REFERENCES public.sign_in_policies(id) ON DELETE SET NULL;


--
-- Name: events fk_rails_a7c2c9984b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_a7c2c9984b FOREIGN KEY (by_client_id) REFERENCES public.clients(id) ON DELETE SET NULL;


--
-- Name: memberships fk_rails_a959f0d1fb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_a959f0d1fb FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: access_requests fk_rails_ab87701c06; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests
    ADD CONSTRAINT fk_rails_ab87701c06 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: organizations fk_rails_ad271c93a4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT fk_rails_ad271c93a4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: subjects fk_rails_ad855a4b96; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subjects
    ADD CONSTRAINT fk_rails_ad855a4b96 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: sessions fk_rails_aec6d92ac2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_rails_aec6d92ac2 FOREIGN KEY (device_id) REFERENCES public.devices(id);


--
-- Name: posix_ids fk_rails_b098b8b421; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posix_ids
    ADD CONSTRAINT fk_rails_b098b8b421 FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: posix_ids fk_rails_b2d483ccf3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.posix_ids
    ADD CONSTRAINT fk_rails_b2d483ccf3 FOREIGN KEY (group_id) REFERENCES public.groups(id) ON DELETE SET NULL;


--
-- Name: providers fk_rails_ba1a501ef5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.providers
    ADD CONSTRAINT fk_rails_ba1a501ef5 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: signing_keys fk_rails_bb7b6b543d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.signing_keys
    ADD CONSTRAINT fk_rails_bb7b6b543d FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: solid_queue_batch_executions fk_rails_bc9f981155; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_batch_executions
    ADD CONSTRAINT fk_rails_bc9f981155 FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: passkeys fk_rails_bd872fde15; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passkeys
    ADD CONSTRAINT fk_rails_bd872fde15 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: replays fk_rails_c020c0da4c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.replays
    ADD CONSTRAINT fk_rails_c020c0da4c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: solid_queue_scheduled_executions fk_rails_c4316f352d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.solid_queue_scheduled_executions
    ADD CONSTRAINT fk_rails_c4316f352d FOREIGN KEY (job_id) REFERENCES public.solid_queue_jobs(id) ON DELETE CASCADE;


--
-- Name: avatars fk_rails_c4fab594a7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.avatars
    ADD CONSTRAINT fk_rails_c4fab594a7 FOREIGN KEY (actor_id) REFERENCES public.actors(id);


--
-- Name: health_checks fk_rails_ca1ff58970; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_checks
    ADD CONSTRAINT fk_rails_ca1ff58970 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: group_members fk_rails_cb9b886ffb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_members
    ADD CONSTRAINT fk_rails_cb9b886ffb FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE CASCADE;


--
-- Name: domain_claims fk_rails_d56f552d49; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_claims
    ADD CONSTRAINT fk_rails_d56f552d49 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: devices fk_rails_d5b7012cbc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT fk_rails_d5b7012cbc FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: access_requests fk_rails_d9b1fd0d35; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.access_requests
    ADD CONSTRAINT fk_rails_d9b1fd0d35 FOREIGN KEY (decided_by_id) REFERENCES public.actors(id) ON DELETE SET NULL;


--
-- Name: providers fk_rails_da84f78e1b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.providers
    ADD CONSTRAINT fk_rails_da84f78e1b FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: delegations fk_rails_daf4c679f6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delegations
    ADD CONSTRAINT fk_rails_daf4c679f6 FOREIGN KEY (connection_id) REFERENCES public.connections(id);


--
-- Name: events fk_rails_e77ed48c6c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.events
    ADD CONSTRAINT fk_rails_e77ed48c6c FOREIGN KEY (client_id) REFERENCES public.clients(id) ON DELETE SET NULL;


--
-- Name: released_nicknames fk_rails_e8a703b505; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.released_nicknames
    ADD CONSTRAINT fk_rails_e8a703b505 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: event_streams fk_rails_e915ff476d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.event_streams
    ADD CONSTRAINT fk_rails_e915ff476d FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: group_members fk_rails_e9fdb70ec5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_members
    ADD CONSTRAINT fk_rails_e9fdb70ec5 FOREIGN KEY (group_id) REFERENCES public.groups(id) ON DELETE CASCADE;


--
-- Name: consents fk_rails_eb0bd2c006; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consents
    ADD CONSTRAINT fk_rails_eb0bd2c006 FOREIGN KEY (client_id) REFERENCES public.clients(id);


--
-- Name: tokens fk_rails_ef7a5301be; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_ef7a5301be FOREIGN KEY (organization_id) REFERENCES public.organizations(id) ON DELETE CASCADE;


--
-- Name: saml_participations fk_rails_f0ae1db9b5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.saml_participations
    ADD CONSTRAINT fk_rails_f0ae1db9b5 FOREIGN KEY (session_id) REFERENCES public.sessions(id) ON DELETE CASCADE;


--
-- Name: subjects fk_rails_f1afff3115; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.subjects
    ADD CONSTRAINT fk_rails_f1afff3115 FOREIGN KEY (actor_id) REFERENCES public.actors(id) ON DELETE CASCADE;


--
-- Name: tokens fk_rails_f1cbd27024; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_f1cbd27024 FOREIGN KEY (root_id) REFERENCES public.tokens(id) ON DELETE SET NULL;


--
-- Name: group_members fk_rails_f45936ea8a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_members
    ADD CONSTRAINT fk_rails_f45936ea8a FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: client_logos fk_rails_f515ce1174; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_logos
    ADD CONSTRAINT fk_rails_f515ce1174 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: tokens fk_rails_f809e5293f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_f809e5293f FOREIGN KEY (device_id) REFERENCES public.devices(id);


--
-- Name: tokens fk_rails_fc9481b3fa; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tokens
    ADD CONSTRAINT fk_rails_fc9481b3fa FOREIGN KEY (session_id) REFERENCES public.sessions(id) ON DELETE SET NULL;


--
-- Name: access_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.access_requests ENABLE ROW LEVEL SECURITY;

--
-- Name: actors; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.actors ENABLE ROW LEVEL SECURITY;

--
-- Name: avatars; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.avatars ENABLE ROW LEVEL SECURITY;

--
-- Name: client_logos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.client_logos ENABLE ROW LEVEL SECURITY;

--
-- Name: clients; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;

--
-- Name: connections; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.connections ENABLE ROW LEVEL SECURITY;

--
-- Name: consents; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.consents ENABLE ROW LEVEL SECURITY;

--
-- Name: delegations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.delegations ENABLE ROW LEVEL SECURITY;

--
-- Name: device_factors; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.device_factors ENABLE ROW LEVEL SECURITY;

--
-- Name: devices; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;

--
-- Name: domain_claims; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.domain_claims ENABLE ROW LEVEL SECURITY;

--
-- Name: event_streams; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.event_streams ENABLE ROW LEVEL SECURITY;

--
-- Name: events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;

--
-- Name: group_members; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;

--
-- Name: groups; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;

--
-- Name: health_checks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.health_checks ENABLE ROW LEVEL SECURITY;

--
-- Name: mail_templates; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.mail_templates ENABLE ROW LEVEL SECURITY;

--
-- Name: memberships; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.memberships ENABLE ROW LEVEL SECURITY;

--
-- Name: namespaces; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.namespaces ENABLE ROW LEVEL SECURITY;

--
-- Name: organizations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;

--
-- Name: passkeys; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.passkeys ENABLE ROW LEVEL SECURITY;

--
-- Name: posix_ids; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.posix_ids ENABLE ROW LEVEL SECURITY;

--
-- Name: profile_fields; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profile_fields ENABLE ROW LEVEL SECURITY;

--
-- Name: providers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.providers ENABLE ROW LEVEL SECURITY;

--
-- Name: released_nicknames; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.released_nicknames ENABLE ROW LEVEL SECURITY;

--
-- Name: replays; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.replays ENABLE ROW LEVEL SECURITY;

--
-- Name: saml_participations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.saml_participations ENABLE ROW LEVEL SECURITY;

--
-- Name: senders; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.senders ENABLE ROW LEVEL SECURITY;

--
-- Name: sessions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;

--
-- Name: sign_in_policies; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.sign_in_policies ENABLE ROW LEVEL SECURITY;

--
-- Name: signal_streams; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.signal_streams ENABLE ROW LEVEL SECURITY;

--
-- Name: signing_keys; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.signing_keys ENABLE ROW LEVEL SECURITY;

--
-- Name: ssh_keys; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ssh_keys ENABLE ROW LEVEL SECURITY;

--
-- Name: subjects; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.subjects ENABLE ROW LEVEL SECURITY;

--
-- Name: access_requests tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.access_requests USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: actors tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.actors USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: avatars tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.avatars USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: client_logos tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.client_logos USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: clients tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.clients USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: connections tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.connections USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: consents tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.consents USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: delegations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.delegations USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: device_factors tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.device_factors USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: devices tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.devices USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: domain_claims tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.domain_claims USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: event_streams tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.event_streams USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: events tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.events USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: group_members tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.group_members USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: groups tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.groups USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: health_checks tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.health_checks USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: mail_templates tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.mail_templates USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: memberships tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.memberships USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: namespaces tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.namespaces USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: organizations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.organizations USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: passkeys tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.passkeys USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: posix_ids tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.posix_ids USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: profile_fields tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.profile_fields USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: providers tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.providers USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: released_nicknames tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.released_nicknames USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: replays tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.replays USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: saml_participations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.saml_participations USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: senders tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.senders USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: sessions tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.sessions USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: sign_in_policies tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.sign_in_policies USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: signal_streams tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.signal_streams USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: signing_keys tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.signing_keys USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: ssh_keys tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.ssh_keys USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: subjects tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.subjects USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: tenant_logos tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.tenant_logos USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: tokens tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.tokens USING ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('masks.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: tenant_logos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenant_logos ENABLE ROW LEVEL SECURITY;

--
-- Name: tokens; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tokens ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261231100000'),
('20261227110000'),
('20261227100000'),
('20261219100000'),
('20261218060000'),
('20261218052000'),
('20261218051000'),
('20261218050000'),
('20261218020000'),
('20261215100000'),
('20261214100000'),
('20261206100000'),
('20261206030000'),
('20261205110000'),
('20261205100000'),
('20261031100000'),
('20261021100000'),
('20261020150000'),
('20261020140000'),
('20261020130000'),
('20261020120000'),
('20261020110000'),
('20261020100000'),
('20261019140000'),
('20261018110000'),
('20261018100000'),
('20261013010000'),
('20261012100000'),
('20261011190000'),
('20261011180000'),
('20261011170000'),
('20261011160000'),
('20261011150000'),
('20261011140000'),
('20261011130000'),
('20261011120000'),
('20261010160000'),
('20261010150000'),
('20261010140000'),
('20261010130000'),
('20261010120000'),
('20261004130000'),
('20261004120000'),
('20261003140000'),
('20261003130000'),
('20261003120000'),
('20260927180000'),
('20260927170000'),
('20260927160000'),
('20260927140500'),
('20260927120000'),
('20260927110000'),
('20260927070000'),
('20260927060000'),
('20260927050000'),
('20260927040000'),
('20260927030000'),
('20260927020000'),
('20260927010000'),
('20260927000000'),
('20260926020000'),
('20260926010000'),
('20260926000000'),
('20260921010000'),
('20260921000000'),
('20260914030000'),
('20260914020000'),
('20260914010000'),
('20260914000000'),
('20260913090000'),
('20260913080000'),
('20260913070000'),
('20260913060000'),
('20260913050000'),
('20260913040000'),
('20260913030000'),
('20260913020000'),
('20260913010000'),
('20260913000000'),
('20260912000000');

