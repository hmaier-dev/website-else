package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"net/http"
	"os"

	"codeberg.org/schnelles_geraet/website-else/backend/internal/migrate"
	"codeberg.org/schnelles_geraet/website-else/backend/internal/server"

	_ "codeberg.org/schnelles_geraet/website-else/backend/internal/events"
	_ "codeberg.org/schnelles_geraet/website-else/backend/internal/mailbox"

	// For future me:
	// Use 'go get -u github.com/mattn/go-sqlite3' to download it
	"embed"
	_ "github.com/mattn/go-sqlite3"
)

//go:embed schema.sql
var ddl string

const port = "3000"

//go:embed internal
var internalFS embed.FS

func main() {
	log.SetFlags(log.LstdFlags | log.Llongfile)
	ctx := context.Background()

	sqlite, err := sql.Open("sqlite3", "./sqlite.db")
	if err != nil {
		log.Fatal(err)
	}
	err = sqlite.Ping()
	if err != nil {
		log.Fatal(err)
	}
	if _, err := sqlite.ExecContext(ctx, ddl); err != nil {
		log.Fatal(err)
	}
	// Neue Spalten in bestehenden Tabellen ergänzen (siehe internal/migrate)
	if err := migrate.Run(ctx, sqlite); err != nil {
		log.Fatal(err)
	}
	srv := server.New(sqlite, internalFS)

	// LISTEN_ADDR z. B. "127.0.0.1:3000", damit das Backend nur lokal hinter
	// dem Webserver erreichbar ist. Standard: alle Adressen, Port 3000 (Docker).
	host := os.Getenv("LISTEN_ADDR")
	if host == "" {
		host = fmt.Sprintf("0.0.0.0:%s", port)
	}
	log.Printf("Starting tool on %s \n", host)
	err = http.ListenAndServe(host, srv.Router)
	if err != nil {
		log.Fatal("cannot listen and server", err)
	}
}
