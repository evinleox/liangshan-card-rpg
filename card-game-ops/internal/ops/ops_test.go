package ops_test

import (
	"bytes"
	"encoding/json"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"card-game-ops/internal/agent"
	"card-game-ops/internal/ops"
	"card-game-ops/internal/web"
)

func TestGMHotReloadAndRollback(t *testing.T) {
	cfgDir := t.TempDir()
	dataDir := t.TempDir()
	initial := `[{"id":1001,"name":"宋江","atk":220}]`
	if err := os.WriteFile(filepath.Join(cfgDir, "heroes.json"), []byte(initial), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(cfgDir, "modules.json"), []byte(`{"shop":true,"cross_boss":true}`), 0o644); err != nil {
		t.Fatal(err)
	}

	var mu sync.Mutex
	rejectReload := false
	lastToggle := ""
	gameAdmin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer admin-secret" {
			w.WriteHeader(403)
			_, _ = w.Write([]byte(`{"code":8}`))
			return
		}
		mu.Lock()
		defer mu.Unlock()
		switch r.URL.Path {
		case "/admin/config/reload":
			if rejectReload {
				w.WriteHeader(400)
				_, _ = w.Write([]byte(`{"code":2}`))
				return
			}
			_, _ = w.Write([]byte(`{"code":0}`))
		case "/admin/module/toggle":
			b, _ := io.ReadAll(r.Body)
			lastToggle = string(b)
			_, _ = w.Write([]byte(`{"code":0}`))
		default:
			w.WriteHeader(404)
		}
	}))
	defer gameAdmin.Close()

	srv, err := ops.New(ops.Options{
		ConfigDir:   cfgDir,
		DataDir:     dataDir,
		AdminURL:    gameAdmin.URL,
		AdminSecret: "admin-secret",
		PanelPass:   "gm-pass",
	})
	if err != nil {
		t.Fatal(err)
	}
	panel := httptest.NewServer(srv.GMHandler(web.GMHandler()))
	defer panel.Close()

	// Route isolation check: GM panel MUST NOT expose release /api/nodes or /api/deploy
	isoResp, _ := http.Get(panel.URL + "/api/nodes")
	isoResp.Body.Close()
	if isoResp.StatusCode != 404 {
		t.Fatalf("expected GM panel to return 404 for /api/nodes, got %d", isoResp.StatusCode)
	}

	doReq := func(method, path string, body string) *http.Response {
		req, _ := http.NewRequest(method, panel.URL+path, strings.NewReader(body))
		req.Header.Set("X-Ops-Pass", "gm-pass")
		req.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		return resp
	}

	// 1. Web UI loads on /
	resp, err := http.Get(panel.URL + "/")
	if err != nil || resp.StatusCode != 200 {
		t.Fatalf("expected embedded web UI 200, got %v %v", resp, err)
	}
	resp.Body.Close()

	// 2. Save valid config & hot reload
	r1 := doReq("PUT", "/api/configs/heroes.json", `{"content":"[{\"id\":1001,\"name\":\"宋江\",\"atk\":260}]","reload":true}`)
	defer r1.Body.Close()
	if r1.StatusCode != 200 {
		b, _ := io.ReadAll(r1.Body)
		t.Fatalf("expected hot reload 200, got %d: %s", r1.StatusCode, string(b))
	}
	var saveRes struct {
		Backup string `json:"backup"`
	}
	_ = json.NewDecoder(r1.Body).Decode(&saveRes)
	if saveRes.Backup == "" {
		t.Fatalf("expected backup created")
	}

	// 3. Reject reload -> auto rollback file on disk
	mu.Lock()
	rejectReload = true
	mu.Unlock()
	r2 := doReq("PUT", "/api/configs/heroes.json", `{"content":"[{\"id\":1001,\"name\":\"宋江\",\"atk\":-999}]","reload":true}`)
	r2.Body.Close()
	if r2.StatusCode != 400 {
		t.Fatalf("expected 400 on rejected reload, got %d", r2.StatusCode)
	}
	disk, _ := os.ReadFile(filepath.Join(cfgDir, "heroes.json"))
	if !strings.Contains(string(disk), `"atk": 260`) {
		t.Fatalf("expected auto rollback to atk=260, got: %s", string(disk))
	}

	// 4. Explicit rollback to initial backup
	mu.Lock()
	rejectReload = false
	mu.Unlock()
	r3 := doReq("POST", "/api/configs/rollback", `{"name":"heroes.json","backup":"`+saveRes.Backup+`","reload":true}`)
	r3.Body.Close()
	if r3.StatusCode != 200 {
		t.Fatalf("rollback failed: %d", r3.StatusCode)
	}
	disk, _ = os.ReadFile(filepath.Join(cfgDir, "heroes.json"))
	if !strings.Contains(string(disk), `220`) {
		t.Fatalf("expected rollback to initial 220, got: %s", string(disk))
	}

	// 5. Module toggle
	r4 := doReq("POST", "/api/modules/toggle", `{"module":"shop","enabled":false}`)
	r4.Body.Close()
	if r4.StatusCode != 200 || !strings.Contains(lastToggle, `"shop"`) {
		t.Fatalf("module toggle failed: %d %s", r4.StatusCode, lastToggle)
	}
}

func TestMultiNodeReleaseAndRollback(t *testing.T) {
	crossAgent, err := agent.New(agent.Config{
		NodeID:  "cross-1",
		Role:    "cross",
		WorkDir: t.TempDir(),
		Token:   "tok-cross",
	})
	if err != nil {
		t.Fatal(err)
	}
	crossSrv := httptest.NewServer(crossAgent.Handler())
	defer crossSrv.Close()

	gateAgent, err := agent.New(agent.Config{
		NodeID:  "gate-1",
		Role:    "gate",
		WorkDir: t.TempDir(),
		Token:   "tok-gate",
	})
	if err != nil {
		t.Fatal(err)
	}
	gateSrv := httptest.NewServer(gateAgent.Handler())
	defer gateSrv.Close()

	srv, err := ops.New(ops.Options{
		DataDir: t.TempDir(),
	})
	if err != nil {
		t.Fatal(err)
	}
	panel := httptest.NewServer(srv.ReleaseHandler(web.ReleaseHandler()))
	defer panel.Close()

	// Route isolation check: Release panel MUST NOT expose GM /api/configs
	isoResp, _ := http.Get(panel.URL + "/api/configs")
	isoResp.Body.Close()
	if isoResp.StatusCode != 404 {
		t.Fatalf("expected Release panel to return 404 for /api/configs, got %d", isoResp.StatusCode)
	}

	postJSON := func(path, body string) map[string]any {
		resp, err := http.Post(panel.URL+path, "application/json", strings.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		var out map[string]any
		_ = json.NewDecoder(resp.Body).Decode(&out)
		if resp.StatusCode != 200 {
			t.Fatalf("%s returned %d: %v", path, resp.StatusCode, out)
		}
		return out
	}

	uploadPkg := func(comp, ver, filename, content string) string {
		var buf bytes.Buffer
		w := multipart.NewWriter(&buf)
		_ = w.WriteField("component", comp)
		_ = w.WriteField("version", ver)
		fw, _ := w.CreateFormFile("file", filename)
		_, _ = fw.Write([]byte(content))
		_ = w.Close()
		resp, err := http.Post(panel.URL+"/api/packages", w.FormDataContentType(), &buf)
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		var out struct {
			Package struct {
				ID string `json:"id"`
			} `json:"package"`
		}
		_ = json.NewDecoder(resp.Body).Decode(&out)
		if out.Package.ID == "" {
			t.Fatalf("upload failed")
		}
		return out.Package.ID
	}

	// Register cross-1 and gate-1
	postJSON("/api/nodes", `{"id":"cross-1","name":"跨服1","role":"cross","agent_url":"`+crossSrv.URL+`","agent_token":"tok-cross"}`)
	postJSON("/api/nodes", `{"id":"gate-1","name":"网关1","role":"gate","agent_url":"`+gateSrv.URL+`","agent_token":"tok-gate"}`)

	// Upload packages
	crossV1 := uploadPkg("cross", "v1.0.0", "cross.bin", "cross-binary-v1")
	crossV2 := uploadPkg("cross", "v1.1.0", "cross.bin", "cross-binary-v2")
	gateV1 := uploadPkg("gate", "v2.0.0", "gate.bin", "gate-binary-v2")

	// Deploy v1 then v2 to cross-1, and v2.0.0 to gate-1
	postJSON("/api/deploy", `{"node_ids":["cross-1"],"package_id":"`+crossV1+`","action":"deploy"}`)
	postJSON("/api/deploy", `{"node_ids":["cross-1"],"package_id":"`+crossV2+`","action":"deploy"}`)
	postJSON("/api/deploy", `{"node_ids":["gate-1"],"package_id":"`+gateV1+`","action":"deploy"}`)

	// Rollback cross-1 back to v1.0.0
	res := postJSON("/api/deploy", `{"node_ids":["cross-1"],"action":"rollback","component":"cross"}`)
	if ok, _ := res["ok"].(bool); !ok {
		t.Fatalf("expected rollback ok, got %v", res)
	}

	// Verify node active versions via /api/nodes probe
	resp, err := http.Get(panel.URL + "/api/nodes")
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var list struct {
		Nodes []ops.NodeWithStatus `json:"nodes"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&list)
	versions := map[string]string{}
	for _, n := range list.Nodes {
		if !n.Online {
			t.Fatalf("expected node %s online", n.ID)
		}
		versions[n.ID] = n.ActiveVersions[n.Role]
	}
	if versions["cross-1"] != "v1.0.0" || versions["gate-1"] != "v2.0.0" {
		t.Fatalf("unexpected active versions: %+v", versions)
	}
}

func TestGMMailAndBroadcastIsolation(t *testing.T) {
	var mailCalled, broadcastCalled bool
	var gotMailTitle, gotBroadcast string
	mockAdmin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/admin/mail/send":
			var body struct {
				TargetUID   int64                `json:"target_uid"`
				Title       string               `json:"title"`
				Content     string               `json:"content"`
				Attachments []ops.MailAttachment `json:"attachments"`
			}
			_ = json.NewDecoder(r.Body).Decode(&body)
			mailCalled = true
			gotMailTitle = body.Title
			_, _ = w.Write([]byte(`{"code":0,"msg":"ok","mail_id":1001}`))
		case "/admin/broadcast":
			var body struct {
				Content string `json:"content"`
			}
			_ = json.NewDecoder(r.Body).Decode(&body)
			broadcastCalled = true
			gotBroadcast = body.Content
			_, _ = w.Write([]byte(`{"code":0,"msg":"ok"}`))
		default:
			http.NotFound(w, r)
		}
	}))
	defer mockAdmin.Close()

	srv, err := ops.New(ops.Options{
		ConfigDir:   t.TempDir(),
		DataDir:     t.TempDir(),
		AdminURL:    mockAdmin.URL,
		AdminSecret: "secret-gm",
	})
	if err != nil {
		t.Fatal(err)
	}

	gmSrv := httptest.NewServer(srv.GMHandler(web.GMHandler()))
	defer gmSrv.Close()
	relSrv := httptest.NewServer(srv.ReleaseHandler(web.ReleaseHandler()))
	defer relSrv.Close()

	// 1. GM mail send succeeds on GMHandler
	mailBody := `{"target_uid":0,"title":"维护补偿","content":"感谢各位好汉支持","attachments":[{"kind":"diamond","id":0,"count":500}]}`
	resp, err := http.Post(gmSrv.URL+"/api/gm/mail/send", "application/json", strings.NewReader(mailBody))
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != 200 || !mailCalled || gotMailTitle != "维护补偿" {
		t.Fatalf("gm mail send failed: status=%d called=%v title=%q", resp.StatusCode, mailCalled, gotMailTitle)
	}

	// 2. GM broadcast succeeds on GMHandler
	bcBody := `{"content":"跨服BOSS即将开启"}`
	resp2, err := http.Post(gmSrv.URL+"/api/gm/broadcast", "application/json", strings.NewReader(bcBody))
	if err != nil {
		t.Fatal(err)
	}
	resp2.Body.Close()
	if resp2.StatusCode != 200 || !broadcastCalled || gotBroadcast != "跨服BOSS即将开启" {
		t.Fatalf("gm broadcast failed: status=%d called=%v content=%q", resp2.StatusCode, broadcastCalled, gotBroadcast)
	}

	// 3. Isolation check: ReleaseHandler MUST return 404 for GM mail & broadcast
	for _, path := range []string{"/api/gm/mail/send", "/api/gm/broadcast"} {
		iso, err := http.Post(relSrv.URL+path, "application/json", strings.NewReader(`{}`))
		if err != nil {
			t.Fatal(err)
		}
		iso.Body.Close()
		if iso.StatusCode != 404 {
			t.Fatalf("expected ReleaseHandler to return 404 for %s, got %d", path, iso.StatusCode)
		}
	}
}
