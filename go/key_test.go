package masks

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"encoding/json"
	"strings"
	"testing"

	"github.com/go-jose/go-jose/v4"
)

func TestANewKeyIsP384AndAP256KeyStillLoads(t *testing.T) {
	key, err := GenerateKey()
	if err != nil {
		t.Fatal(err)
	}

	if !strings.Contains(string(key.PublicJWK()), `"crv":"P-384"`) || !strings.Contains(string(key.PublicJWK()), `"alg":"ES384"`) {
		t.Fatalf("a new key is %s", key.PublicJWK())
	}

	for curve, alg := range map[elliptic.Curve]string{elliptic.P256(): "ES256", elliptic.P521(): ""} {
		private, err := ecdsa.GenerateKey(curve, rand.Reader)
		if err != nil {
			t.Fatal(err)
		}

		encoded, err := json.Marshal(jose.JSONWebKey{Key: private})
		if err != nil {
			t.Fatal(err)
		}

		read, err := ParseKey(encoded)

		switch {
		case alg == "" && err == nil:
			t.Fatalf("a %s key was accepted", curve.Params().Name)
		case alg != "" && (err != nil || !strings.Contains(string(read.PublicJWK()), `"alg":"`+alg+`"`)):
			t.Fatalf("a %s key did not load as %s: %v", curve.Params().Name, alg, err)
		}
	}
}
