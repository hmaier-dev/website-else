package shop

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

// Der Katalog lässt sich auch als Datei lesen (file://), z. B. aus dem Nix-Store.
func TestCatalogFromFile(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "index.json")
	raw, err := json.Marshal(testCatalog())
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}

	c, err := NewHTTPCatalog("file://" + path).Get(context.Background())
	if err != nil {
		t.Fatalf("Katalog aus Datei: %v", err)
	}
	if len(c.Products) != len(testCatalog().Products) {
		t.Fatalf("%d Produkte gelesen, erwartet %d", len(c.Products), len(testCatalog().Products))
	}

	if _, err := NewHTTPCatalog("file://" + filepath.Join(dir, "fehlt.json")).Get(context.Background()); err == nil {
		t.Fatal("fehlende Datei sollte einen Fehler liefern")
	}
}
