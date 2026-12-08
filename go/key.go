package masks

import (
	"crypto"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"

	"github.com/go-jose/go-jose/v4"
	"github.com/go-jose/go-jose/v4/jwt"
)

type Key struct {
	private *ecdsa.PrivateKey
	public  jose.JSONWebKey
	prover  jose.Signer
	asserts jose.Signer
}

func GenerateKey() (*Key, error) {
	held, err := ecdsa.GenerateKey(elliptic.P384(), rand.Reader)
	if err != nil {
		return nil, err
	}

	return keyFor(held)
}

func ParseKey(data []byte) (*Key, error) {
	var held jose.JSONWebKey

	if err := held.UnmarshalJSON(data); err != nil {
		return nil, err
	}

	private, ok := held.Key.(*ecdsa.PrivateKey)
	if !ok {
		return nil, errKeyCurve
	}

	return keyFor(private)
}

var errKeyCurve = errors.New("masks: a key is a private P-384 or P-256 key")

func signingAlgorithm(private *ecdsa.PrivateKey) (jose.SignatureAlgorithm, error) {
	switch private.Curve {
	case elliptic.P384():
		return jose.ES384, nil
	case elliptic.P256():
		return jose.ES256, nil
	default:
		return "", errKeyCurve
	}
}

func keyFor(private *ecdsa.PrivateKey) (*Key, error) {
	algorithm, err := signingAlgorithm(private)
	if err != nil {
		return nil, err
	}

	public := jose.JSONWebKey{Key: &private.PublicKey, Algorithm: string(algorithm), Use: "sig"}

	kid, err := thumbprint(public)
	if err != nil {
		return nil, err
	}

	public.KeyID = kid
	signing := jose.SigningKey{Algorithm: algorithm, Key: private}

	prover, err := jose.NewSigner(signing, (&jose.SignerOptions{EmbedJWK: true}).WithType(proofType))
	if err != nil {
		return nil, err
	}

	asserts, err := jose.NewSigner(signing, (&jose.SignerOptions{}).WithType("JWT").WithHeader("kid", kid))
	if err != nil {
		return nil, err
	}

	return &Key{private: private, public: public, prover: prover, asserts: asserts}, nil
}

func thumbprint(key jose.JSONWebKey) (string, error) {
	held, err := key.Thumbprint(crypto.SHA256)
	if err != nil {
		return "", err
	}

	return base64.RawURLEncoding.EncodeToString(held), nil
}

func (k *Key) MarshalJSON() ([]byte, error) {
	return jose.JSONWebKey{Key: k.private, KeyID: k.public.KeyID, Algorithm: k.public.Algorithm, Use: k.public.Use}.MarshalJSON()
}

func (k *Key) UnmarshalJSON(data []byte) error {
	held, err := ParseKey(data)
	if err != nil {
		return err
	}

	*k = *held

	return nil
}

func (k *Key) Thumbprint() string {
	return k.public.KeyID
}

func (k *Key) PublicJWK() json.RawMessage {
	held, _ := k.public.MarshalJSON()

	return held
}

func (k *Key) JWKS() json.RawMessage {
	held, _ := json.Marshal(jose.JSONWebKeySet{Keys: []jose.JSONWebKey{k.public}})

	return held
}

func (k *Key) assert(claims jwt.Claims) (string, error) {
	return jwt.Signed(k.asserts).Claims(claims).Serialize()
}
