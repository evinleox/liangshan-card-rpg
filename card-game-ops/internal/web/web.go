package web

import (
	_ "embed"
	"net/http"
)

//go:embed gm.html
var gmHTML []byte

//go:embed release.html
var releaseHTML []byte

func servePage(page []byte) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" && r.URL.Path != "/index.html" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write(page)
	})
}

func GMHandler() http.Handler      { return servePage(gmHTML) }
func ReleaseHandler() http.Handler { return servePage(releaseHTML) }
