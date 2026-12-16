// Package agent runs on target game servers (gate, game, cross, login, allinone)
// to securely receive verified release packages and execute whitelisted lifecycle commands.
package agent

import (
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
)

type Config struct {
	NodeID      string
	Role        string // gate | game | cross | login | allinone
	WorkDir     string
	Token       string
	AdminURL    string // Optional local game admin URL for reload
	AdminSecret string
	OnDeploy    func(component, version, filePath string) error // Optional local restart hook
}

type Status struct {
	NodeID          string            `json:"node_id"`
	Role            string            `json:"role"`
	OS              string            `json:"os"`
	Arch            string            `json:"arch"`
	UptimeSeconds   int64             `json:"uptime_seconds"`
	ActiveVersions  map[string]string `json:"active_versions"`
	PreviousVersion map[string]string `json:"previous_versions"`
	StagedCount     int               `json:"staged_count"`
}

type stagedPkg struct {
	Component string `json:"component"`
	Version   string `json:"version"`
	Filename  string `json:"filename"`
	SHA256    string `json:"sha256"`
	Size      int64  `json:"size"`
	Path      string `json:"path"`
	Received  string `json:"received_at"`
}

type CommandReq struct {
	Action    string `json:"action"` // deploy | reload | rollback | status
	Component string `json:"component"`
	Version   string `json:"version"`
}

type CommandResp struct {
	OK      bool   `json:"ok"`
	Action  string `json:"action"`
	Message string `json:"message"`
	Version string `json:"version,omitempty"`
}

type Agent struct {
	cfg       Config
	startedAt time.Time
	mu        sync.Mutex
	active    map[string]string
	previous  map[string]string
	staged    map[string]stagedPkg // key = component + "@" + version
	client    *http.Client
}

func New(cfg Config) (*Agent, error) {
	if cfg.WorkDir == "" {
		return nil, fmt.Errorf("agent: work dir required")
	}
	if err := os.MkdirAll(filepath.Join(cfg.WorkDir, "releases"), 0o755); err != nil {
		return nil, err
	}
	if err := os.MkdirAll(filepath.Join(cfg.WorkDir, "current"), 0o755); err != nil {
		return nil, err
	}
	if err := os.MkdirAll(filepath.Join(cfg.WorkDir, "previous"), 0o755); err != nil {
		return nil, err
	}
	a := &Agent{
		cfg:       cfg,
		startedAt: time.Now(),
		active:    map[string]string{},
		previous:  map[string]string{},
		staged:    map[string]stagedPkg{},
		client:    &http.Client{Timeout: 10 * time.Second},
	}
	a.loadState()
	return a, nil
}

func (a *Agent) statePath() string {
	return filepath.Join(a.cfg.WorkDir, "agent_state.json")
}

func (a *Agent) loadState() {
	b, err := os.ReadFile(a.statePath())
	if err != nil {
		return
	}
	var snap struct {
		Active   map[string]string    `json:"active"`
		Previous map[string]string    `json:"previous"`
		Staged   map[string]stagedPkg `json:"staged"`
	}
	if json.Unmarshal(b, &snap) == nil {
		if snap.Active != nil {
			a.active = snap.Active
		}
		if snap.Previous != nil {
			a.previous = snap.Previous
		}
		if snap.Staged != nil {
			a.staged = snap.Staged
		}
	}
}

func (a *Agent) saveState() {
	snap := map[string]any{
		"active":   a.active,
		"previous": a.previous,
		"staged":   a.staged,
	}
	b, err := json.MarshalIndent(snap, "", "  ")
	if err == nil {
		_ = os.WriteFile(a.statePath(), b, 0o644)
	}
}

func (a *Agent) auth(r *http.Request) bool {
	if a.cfg.Token == "" {
		return true
	}
	return subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+a.cfg.Token)) == 1
}

func cleanSegment(s string) (string, bool) {
	s = strings.TrimSpace(s)
	if s == "" || len(s) > 64 || strings.Contains(s, "..") || strings.ContainsAny(s, `/\ `) {
		return "", false
	}
	return s, true
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func (a *Agent) Handler() http.Handler {
	mux := http.NewServeMux()
	wrap := func(h http.HandlerFunc) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			if !a.auth(r) {
				writeJSON(w, http.StatusUnauthorized, CommandResp{OK: false, Message: "unauthorized"})
				return
			}
			h(w, r)
		}
	}
	mux.HandleFunc("GET /agent/status", wrap(a.handleStatus))
	mux.HandleFunc("POST /agent/upload", wrap(a.handleUpload))
	mux.HandleFunc("POST /agent/command", wrap(a.handleCommand))
	return mux
}

func (a *Agent) handleStatus(w http.ResponseWriter, _ *http.Request) {
	a.mu.Lock()
	active := make(map[string]string, len(a.active))
	for k, v := range a.active {
		active[k] = v
	}
	prev := make(map[string]string, len(a.previous))
	for k, v := range a.previous {
		prev[k] = v
	}
	stagedCount := len(a.staged)
	a.mu.Unlock()

	writeJSON(w, http.StatusOK, Status{
		NodeID:          a.cfg.NodeID,
		Role:            a.cfg.Role,
		OS:              runtime.GOOS,
		Arch:            runtime.GOARCH,
		UptimeSeconds:   int64(time.Since(a.startedAt).Seconds()),
		ActiveVersions:  active,
		PreviousVersion: prev,
		StagedCount:     stagedCount,
	})
}

func (a *Agent) handleUpload(w http.ResponseWriter, r *http.Request) {
	comp, ok1 := cleanSegment(r.Header.Get("X-Component"))
	ver, ok2 := cleanSegment(r.Header.Get("X-Package-Version"))
	expectedSHA := strings.ToLower(strings.TrimSpace(r.Header.Get("X-Package-SHA256")))
	filename := filepath.Base(strings.TrimSpace(r.Header.Get("X-Package-Filename")))
	if !ok1 || !ok2 || filename == "" || filename == "." || filename == ".." {
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Message: "invalid component, version or filename"})
		return
	}

	dir := filepath.Join(a.cfg.WorkDir, "releases", comp, ver)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Message: err.Error()})
		return
	}
	dst := filepath.Join(dir, filename)
	f, err := os.Create(dst)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Message: err.Error()})
		return
	}
	hasher := sha256.New()
	n, copyErr := io.Copy(io.MultiWriter(f, hasher), http.MaxBytesReader(w, r.Body, 256<<20))
	closeErr := f.Close()
	if copyErr != nil || closeErr != nil {
		_ = os.Remove(dst)
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Message: "upload stream failed"})
		return
	}
	actualSHA := hex.EncodeToString(hasher.Sum(nil))
	if expectedSHA != "" && actualSHA != expectedSHA {
		_ = os.Remove(dst)
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Message: fmt.Sprintf("sha256 mismatch: expected %s got %s", expectedSHA, actualSHA)})
		return
	}

	a.mu.Lock()
	a.staged[comp+"@"+ver] = stagedPkg{
		Component: comp,
		Version:   ver,
		Filename:  filename,
		SHA256:    actualSHA,
		Size:      n,
		Path:      dst,
		Received:  time.Now().Format(time.RFC3339),
	}
	a.saveState()
	a.mu.Unlock()

	writeJSON(w, http.StatusOK, CommandResp{
		OK:      true,
		Action:  "upload",
		Version: ver,
		Message: fmt.Sprintf("staged %s@%s (%d bytes, sha256=%s)", comp, ver, n, actualSHA[:12]),
	})
}

func (a *Agent) handleCommand(w http.ResponseWriter, r *http.Request) {
	var req CommandReq
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 8192)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Message: "invalid json"})
		return
	}
	switch req.Action {
	case "status":
		a.handleStatus(w, r)
	case "deploy":
		a.execDeploy(w, req)
	case "rollback":
		a.execRollback(w, req)
	case "reload":
		a.execReload(w)
	default:
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Action: req.Action, Message: "unsupported command (allowed: deploy, reload, rollback, status)"})
	}
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

func (a *Agent) execDeploy(w http.ResponseWriter, req CommandReq) {
	comp, ok1 := cleanSegment(req.Component)
	ver, ok2 := cleanSegment(req.Version)
	if !ok1 || !ok2 {
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Action: "deploy", Message: "invalid component or version"})
		return
	}
	a.mu.Lock()
	pkg, exists := a.staged[comp+"@"+ver]
	if !exists {
		a.mu.Unlock()
		writeJSON(w, http.StatusNotFound, CommandResp{OK: false, Action: "deploy", Message: "package not staged on node: " + comp + "@" + ver})
		return
	}
	curFile := filepath.Join(a.cfg.WorkDir, "current", comp+".pkg")
	prevFile := filepath.Join(a.cfg.WorkDir, "previous", comp+".pkg")
	if prevVer, ok := a.active[comp]; ok && prevVer != "" {
		if _, err := os.Stat(curFile); err == nil {
			_ = copyFile(curFile, prevFile)
			a.previous[comp] = prevVer
		}
	}
	if err := copyFile(pkg.Path, curFile); err != nil {
		a.mu.Unlock()
		writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Action: "deploy", Message: "deploy copy failed: " + err.Error()})
		return
	}
	if a.cfg.OnDeploy != nil {
		if err := a.cfg.OnDeploy(comp, ver, curFile); err != nil {
			a.mu.Unlock()
			writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Action: "deploy", Message: "restart hook failed: " + err.Error()})
			return
		}
	}
	a.active[comp] = ver
	a.saveState()
	a.mu.Unlock()

	writeJSON(w, http.StatusOK, CommandResp{
		OK:      true,
		Action:  "deploy",
		Version: ver,
		Message: fmt.Sprintf("deployed %s@%s -> %s", comp, ver, curFile),
	})
}

func (a *Agent) execRollback(w http.ResponseWriter, req CommandReq) {
	comp, ok := cleanSegment(req.Component)
	if !ok {
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Action: "rollback", Message: "invalid component"})
		return
	}
	a.mu.Lock()
	prevVer, hasPrev := a.previous[comp]
	prevFile := filepath.Join(a.cfg.WorkDir, "previous", comp+".pkg")
	curFile := filepath.Join(a.cfg.WorkDir, "current", comp+".pkg")
	if !hasPrev || prevVer == "" {
		a.mu.Unlock()
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Action: "rollback", Message: "no previous version to rollback for " + comp})
		return
	}
	if err := copyFile(prevFile, curFile); err != nil {
		a.mu.Unlock()
		writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Action: "rollback", Message: "rollback copy failed: " + err.Error()})
		return
	}
	if a.cfg.OnDeploy != nil {
		if err := a.cfg.OnDeploy(comp, prevVer, curFile); err != nil {
			a.mu.Unlock()
			writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Action: "rollback", Message: "restart hook failed: " + err.Error()})
			return
		}
	}
	a.active[comp] = prevVer
	delete(a.previous, comp)
	a.saveState()
	a.mu.Unlock()

	writeJSON(w, http.StatusOK, CommandResp{
		OK:      true,
		Action:  "rollback",
		Version: prevVer,
		Message: fmt.Sprintf("rolled back %s to %s", comp, prevVer),
	})
}

func (a *Agent) execReload(w http.ResponseWriter) {
	if a.cfg.AdminURL == "" {
		writeJSON(w, http.StatusBadRequest, CommandResp{OK: false, Action: "reload", Message: "agent has no local admin_url configured"})
		return
	}
	url := strings.TrimRight(a.cfg.AdminURL, "/") + "/admin/config/reload"
	httpReq, err := http.NewRequest(http.MethodPost, url, strings.NewReader("{}"))
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, CommandResp{OK: false, Action: "reload", Message: err.Error()})
		return
	}
	httpReq.Header.Set("Content-Type", "application/json")
	if a.cfg.AdminSecret != "" {
		httpReq.Header.Set("Authorization", "Bearer "+a.cfg.AdminSecret)
	}
	resp, err := a.client.Do(httpReq)
	if err != nil {
		writeJSON(w, http.StatusBadGateway, CommandResp{OK: false, Action: "reload", Message: "local reload failed: " + err.Error()})
		return
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
	if resp.StatusCode >= 300 {
		writeJSON(w, http.StatusBadGateway, CommandResp{OK: false, Action: "reload", Message: fmt.Sprintf("admin returned %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))})
		return
	}
	writeJSON(w, http.StatusOK, CommandResp{OK: true, Action: "reload", Message: "reloaded config on local node: " + strings.TrimSpace(string(body))})
}
