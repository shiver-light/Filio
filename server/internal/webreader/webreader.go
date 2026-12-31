package webreader

import (
	_ "embed"
	"encoding/json"
	"html/template"
	"net/http"
)

//go:embed reader.html
var readerHTML string

var pageTmpl = template.Must(template.New("reader").Parse(readerHTML))

type BootstrapData struct {
	ShareID          string `json:"shareId"`
	APIBase          string `json:"apiBase"`
	Title            string `json:"title"`
	AuthorName       string `json:"authorName"`
	VersionNumber    string `json:"versionNumber"`
	RequiresPasscode bool   `json:"requiresPasscode"`
	IsRevoked        bool   `json:"isRevoked"`
	IsExpired        bool   `json:"isExpired"`
	NotFound         bool   `json:"notFound"`
	AllowDownload    bool   `json:"allowDownload"`
}

type pageViewModel struct {
	PageTitle     string
	OGTitle       string
	OGDescription string
	BootstrapJSON template.JS
}

func Render(w http.ResponseWriter, statusCode int, data BootstrapData) {
	rawJSON, _ := json.Marshal(data)

	pageTitle := "Folio · 成册"
	ogTitle := "Folio · 私人诗集赠阅"
	ogDesc := "每个人都可以拥有一本自己的诗集。"
	if !data.NotFound && data.Title != "" {
		if data.AuthorName != "" {
			pageTitle = data.Title + " · " + data.AuthorName + " — Folio"
			ogTitle = data.Title + " — " + data.AuthorName
		} else {
			pageTitle = data.Title + " — Folio"
			ogTitle = data.Title
		}
		// Privacy: never expose private dedication or passcode in OG meta tags.
		ogDesc = "一本由 Folio（成册）制作的电子诗集。"
	}

	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("X-Robots-Tag", "noindex, nofollow")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(statusCode)
	_ = pageTmpl.Execute(w, pageViewModel{
		PageTitle:     pageTitle,
		OGTitle:       ogTitle,
		OGDescription: ogDesc,
		BootstrapJSON: template.JS(rawJSON),
	})
}
