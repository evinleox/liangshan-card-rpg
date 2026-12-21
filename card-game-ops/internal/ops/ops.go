// Package ops implements the GM config hot-reload, module toggle,
// and multi-node release deployment backend.
package ops

import (
	"bytes"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

type Options struct {
	ConfigDir   string // e.g. ../card-game-server/configs
	DataDir     string // e.g. ./data
	AdminURL    string // Default Game/Login Admin URL, e.g. http://127.0.0.1:8080
	AdminSecret string // Bearer secret for Game/Login /admin/*
	PanelPass   string // Optional Web UI Bearer/X-Ops-Pass
	WebHandler  http.Handler
}

type Node struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	Role        string `json:"role"` // gate | game | cross | login | allinone
	AgentURL    string `json:"agent_url"`
	AgentToken  string `json:"agent_token,omitempty"`
	AdminURL    string `json:"admin_url,omitempty"`
	AdminSecret string `json:"admin_secret,omitempty"`
}

type NodeWithStatus struct {
	Node
	Online         bool              `json:"online"`
	ActiveVersions map[string]string `json:"active_versions,omitempty"`
	Error          string            `json:"error,omitempty"`
}

type Package struct {
	ID         string `json:"id"`
	Component  string `json:"component"` // gate | game | cross | login | allinone | configs
	Version    string `json:"version"`
	Filename   string `json:"filename"`
	SHA256     string `json:"sha256"`
	Size       int64  `json:"size"`
	Notes      string `json:"notes"`
	UploadedAt string `json:"uploaded_at"`
	filePath   string
}

type AuditEntry struct {
	Time   string `json:"time"`
	Action string `json:"action"`
	Target string `json:"target"`
	OK     bool   `json:"ok"`
	Detail string `json:"detail"`
}

type Server struct {
	opts    Options
	client  *http.Client
	mu      sync.Mutex
	nodes   map[string]Node
	pkgs    map[string]Package
	modules map[string]bool
	audits  []AuditEntry
}

func New(opts Options) (*Server, error) {
	if opts.DataDir == "" {
		opts.DataDir = "./data"
	}
	for _, sub := range []string{"backups", "packages"} {
		if err := os.MkdirAll(filepath.Join(opts.DataDir, sub), 0o755); err != nil {
			return nil, err
		}
	}
	s := &Server{
		opts:    opts,
		client:  &http.Client{Timeout: 20 * time.Second},
		nodes:   map[string]Node{},
		pkgs:    map[string]Package{},
		modules: map[string]bool{},
	}
	s.loadState()
	s.loadDefaultModules()
	return s, nil
}

func (s *Server) stateFile() string {
	return filepath.Join(s.opts.DataDir, "ops_state.json")
}

func (s *Server) loadState() {
	b, err := os.ReadFile(s.stateFile())
	if err != nil {
		return
	}
	var st struct {
		Nodes  map[string]Node    `json:"nodes"`
		Pkgs   map[string]Package `json:"packages"`
		Audits []AuditEntry       `json:"audits"`
	}
	if json.Unmarshal(b, &st) == nil {
		if st.Nodes != nil {
			s.nodes = st.Nodes
		}
		if st.Pkgs != nil {
			for k, p := range st.Pkgs {
				p.filePath = filepath.Join(s.opts.DataDir, "packages", p.ID+"_"+p.Filename)
				s.pkgs[k] = p
			}
		}
		s.audits = st.Audits
	}
}

func (s *Server) saveStateLocked() {
	st := map[string]any{
		"nodes":    s.nodes,
		"packages": s.pkgs,
		"audits":   s.audits,
	}
	if b, err := json.MarshalIndent(st, "", "  "); err == nil {
		_ = os.WriteFile(s.stateFile(), b, 0o644)
	}
}

func (s *Server) loadDefaultModules() {
	if s.opts.ConfigDir == "" {
		return
	}
	b, err := os.ReadFile(filepath.Join(s.opts.ConfigDir, "modules.json"))
	if err != nil {
		return
	}
	var m map[string]bool
	if json.Unmarshal(b, &m) == nil {
		s.mu.Lock()
		for k, v := range m {
			s.modules[k] = v
		}
		s.mu.Unlock()
	}
}

func (s *Server) addAudit(action, target string, ok bool, detail string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.audits = append([]AuditEntry{{
		Time:   time.Now().Format("2006-01-02 15:04:05"),
		Action: action,
		Target: target,
		OK:     ok,
		Detail: detail,
	}}, s.audits...)
	if len(s.audits) > 100 {
		s.audits = s.audits[:100]
	}
	s.saveStateLocked()
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func (s *Server) checkPass(r *http.Request) bool {
	if s.opts.PanelPass == "" {
		return true
	}
	got := r.Header.Get("X-Ops-Pass")
	if got == "" {
		got = strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	}
	return subtle.ConstantTimeCompare([]byte(got), []byte(s.opts.PanelPass)) == 1
}

func (s *Server) apiWrap(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !s.checkPass(r) {
			writeJSON(w, http.StatusUnauthorized, map[string]any{"ok": false, "error": "口令错误或未登录"})
			return
		}
		h(w, r)
	}
}

// GMHandler serves ONLY the Game Designer (策划) endpoints:
// config hot-reload, rollback, module toggles, GM mail/broadcast, and audit logs.
func (s *Server) GMHandler(webHandler http.Handler) http.Handler {
	mux := http.NewServeMux()
	api := s.apiWrap
	mux.HandleFunc("GET /api/meta", api(s.handleMeta))
	mux.HandleFunc("GET /api/configs", api(s.handleListConfigs))
	mux.HandleFunc("GET /api/configs/{name}", api(s.handleGetConfig))
	mux.HandleFunc("PUT /api/configs/{name}", api(s.handleSaveConfig))
	mux.HandleFunc("POST /api/configs/reload", api(s.handleReloadConfig))
	mux.HandleFunc("POST /api/configs/rollback", api(s.handleRollbackConfig))
	mux.HandleFunc("GET /api/modules", api(s.handleListModules))
	mux.HandleFunc("POST /api/modules/toggle", api(s.handleToggleModule))
	mux.HandleFunc("POST /api/gm/mail/send", api(s.handleSendMail))
	mux.HandleFunc("POST /api/gm/broadcast", api(s.handleBroadcast))
	mux.HandleFunc("GET /api/audit", api(s.handleAudit))
	if webHandler != nil {
		mux.Handle("/", webHandler)
	}
	return mux
}

// ReleaseHandler serves ONLY the DevOps (运维) endpoints:
// node inventory, package uploads, targeted remote deploy/rollback, and audit logs.
func (s *Server) ReleaseHandler(webHandler http.Handler) http.Handler {
	mux := http.NewServeMux()
	api := s.apiWrap
	mux.HandleFunc("GET /api/meta", api(s.handleMeta))
	mux.HandleFunc("GET /api/nodes", api(s.handleListNodes))
	mux.HandleFunc("POST /api/nodes", api(s.handleSaveNode))
	mux.HandleFunc("DELETE /api/nodes/{id}", api(s.handleDeleteNode))
	mux.HandleFunc("GET /api/packages", api(s.handleListPackages))
	mux.HandleFunc("POST /api/packages", api(s.handleUploadPackage))
	mux.HandleFunc("DELETE /api/packages/{id}", api(s.handleDeletePackage))
	mux.HandleFunc("POST /api/deploy", api(s.handleDeploy))
	mux.HandleFunc("GET /api/audit", api(s.handleAudit))
	if webHandler != nil {
		mux.Handle("/", webHandler)
	}
	return mux
}

func (s *Server) handleMeta(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":         true,
		"config_dir": s.opts.ConfigDir,
		"admin_url":  s.opts.AdminURL,
		"auth":       s.opts.PanelPass != "",
	})
}

func validJSONName(name string) bool {
	return name != "" && !strings.Contains(name, "..") && !strings.ContainsAny(name, `/\ `) && strings.HasSuffix(name, ".json") && filepath.Base(name) == name
}

func fileSHA256(b []byte) string {
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}

func (s *Server) handleListConfigs(w http.ResponseWriter, _ *http.Request) {
	entries, err := os.ReadDir(s.opts.ConfigDir)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	type item struct {
		Name    string `json:"name"`
		Size    int64  `json:"size"`
		ModTime string `json:"mod_time"`
		SHA256  string `json:"sha256"`
	}
	var list []item
	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(e.Name(), ".json") {
			continue
		}
		info, _ := e.Info()
		b, _ := os.ReadFile(filepath.Join(s.opts.ConfigDir, e.Name()))
		list = append(list, item{
			Name:    e.Name(),
			Size:    info.Size(),
			ModTime: info.ModTime().Format("2006-01-02 15:04:05"),
			SHA256:  fileSHA256(b)[:12],
		})
	}
	sort.Slice(list, func(i, j int) bool { return list[i].Name < list[j].Name })
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "configs": list})
}

func (s *Server) listBackups(name string) []string {
	entries, err := os.ReadDir(filepath.Join(s.opts.DataDir, "backups"))
	if err != nil {
		return nil
	}
	suffix := "_" + name
	var out []string
	for _, e := range entries {
		if !e.IsDir() && strings.HasSuffix(e.Name(), suffix) {
			out = append(out, e.Name())
		}
	}
	sort.Sort(sort.Reverse(sort.StringSlice(out)))
	if len(out) > 15 {
		out = out[:15]
	}
	return out
}

func (s *Server) handleGetConfig(w http.ResponseWriter, r *http.Request) {
	name := r.PathValue("name")
	if !validJSONName(name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "非法文件名"})
		return
	}
	b, err := os.ReadFile(filepath.Join(s.opts.ConfigDir, name))
	if err != nil {
		writeJSON(w, http.StatusNotFound, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"name":    name,
		"content": string(b),
		"sha256":  fileSHA256(b)[:12],
		"backups": s.listBackups(name),
	})
}

func (s *Server) callAdmin(adminURL, secret, path string, payload any) (int, string, error) {
	if adminURL == "" {
		adminURL = s.opts.AdminURL
		secret = s.opts.AdminSecret
	}
	if adminURL == "" {
		return 0, "", fmt.Errorf("未配置游戏服 AdminURL")
	}
	body, _ := json.Marshal(payload)
	req, err := http.NewRequest(http.MethodPost, strings.TrimRight(adminURL, "/")+path, bytes.NewReader(body))
	if err != nil {
		return 0, "", err
	}
	req.Header.Set("Content-Type", "application/json")
	if secret != "" {
		req.Header.Set("Authorization", "Bearer "+secret)
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return 0, "", err
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, 8192))
	return resp.StatusCode, strings.TrimSpace(string(raw)), nil
}

func (s *Server) handleSaveConfig(w http.ResponseWriter, r *http.Request) {
	name := r.PathValue("name")
	if !validJSONName(name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "非法文件名"})
		return
	}
	var req struct {
		Content  string `json:"content"`
		Reload   bool   `json:"reload"`
		AdminURL string `json:"admin_url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4<<20)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "请求解析失败"})
		return
	}
	if !json.Valid([]byte(req.Content)) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "JSON 语法错误，已拒绝写入"})
		return
	}
	var pretty bytes.Buffer
	_ = json.Indent(&pretty, []byte(req.Content), "", "  ")
	pretty.WriteByte('\n')

	targetPath := filepath.Join(s.opts.ConfigDir, name)
	oldBytes, hadOld := readFileOpt(targetPath)
	backupName := ""
	if hadOld {
		backupName = fmt.Sprintf("%s_%09d_%s", time.Now().Format("20060102_150405"), time.Now().Nanosecond(), name)
		_ = os.WriteFile(filepath.Join(s.opts.DataDir, "backups", backupName), oldBytes, 0o644)
	}
	if err := os.WriteFile(targetPath, pretty.Bytes(), 0o644); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": err.Error()})
		return
	}

	reloadMsg := "已保存配置（未触发热更）"
	if req.Reload {
		status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/config/reload", map[string]any{})
		if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
			// Roll back file immediately so disk never diverges from live server
			if hadOld {
				_ = os.WriteFile(targetPath, oldBytes, 0o644)
			}
			errMsg := fmt.Sprintf("热更新被游戏服拒绝（已自动回滚旧表）: status=%d body=%s err=%v", status, respBody, err)
			s.addAudit("config_hot_reload", name, false, errMsg)
			writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": errMsg, "rolled_back": true})
			return
		}
		reloadMsg = "保存并线上热更新成功: " + respBody
	}
	if name == "modules.json" {
		s.loadDefaultModules()
	}
	s.addAudit("config_hot_reload", name, true, reloadMsg)
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":      true,
		"message": reloadMsg,
		"backup":  backupName,
		"backups": s.listBackups(name),
	})
}

func readFileOpt(p string) ([]byte, bool) {
	b, err := os.ReadFile(p)
	return b, err == nil
}

func (s *Server) handleReloadConfig(w http.ResponseWriter, r *http.Request) {
	var req struct {
		AdminURL string `json:"admin_url"`
	}
	_ = json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&req)
	status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/config/reload", map[string]any{})
	if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
		msg := fmt.Sprintf("热重载失败: status=%d body=%s err=%v", status, respBody, err)
		s.addAudit("config_reload", "all", false, msg)
		writeJSON(w, http.StatusBadGateway, map[string]any{"ok": false, "error": msg})
		return
	}
	s.addAudit("config_reload", "all", true, respBody)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "message": "全量数据表热更新成功: " + respBody})
}

func (s *Server) handleRollbackConfig(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name     string `json:"name"`
		Backup   string `json:"backup"`
		Reload   bool   `json:"reload"`
		AdminURL string `json:"admin_url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&req); err != nil || !validJSONName(req.Name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "参数非法"})
		return
	}
	if filepath.Base(req.Backup) != req.Backup || !strings.HasSuffix(req.Backup, "_"+req.Name) {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "非法备份文件名"})
		return
	}
	b, err := os.ReadFile(filepath.Join(s.opts.DataDir, "backups", req.Backup))
	if err != nil {
		writeJSON(w, http.StatusNotFound, map[string]any{"ok": false, "error": "备份不存在"})
		return
	}
	if err := os.WriteFile(filepath.Join(s.opts.ConfigDir, req.Name), b, 0o644); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	msg := "已回滚至备份 " + req.Backup
	if req.Reload {
		status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/config/reload", map[string]any{})
		if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
			errMsg := fmt.Sprintf("文件已回滚但线上重载失败: status=%d body=%s err=%v", status, respBody, err)
			s.addAudit("config_rollback", req.Name, false, errMsg)
			writeJSON(w, http.StatusBadGateway, map[string]any{"ok": false, "error": errMsg})
			return
		}
		msg += " 并热更新生效"
	}
	s.addAudit("config_rollback", req.Name, true, msg)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "message": msg, "content": string(b)})
}

func (s *Server) handleListModules(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	out := make(map[string]bool, len(s.modules))
	for k, v := range s.modules {
		out[k] = v
	}
	s.mu.Unlock()
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "modules": out})
}

func (s *Server) handleToggleModule(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Module   string `json:"module"`
		Enabled  bool   `json:"enabled"`
		AdminURL string `json:"admin_url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&req); err != nil || req.Module == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "参数非法"})
		return
	}
	status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/module/toggle", map[string]any{
		"module":  req.Module,
		"enabled": req.Enabled,
	})
	if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
		msg := fmt.Sprintf("切换模块失败: status=%d body=%s err=%v", status, respBody, err)
		s.addAudit("module_toggle", req.Module, false, msg)
		writeJSON(w, http.StatusBadGateway, map[string]any{"ok": false, "error": msg})
		return
	}
	s.mu.Lock()
	s.modules[req.Module] = req.Enabled
	s.mu.Unlock()
	s.addAudit("module_toggle", req.Module, true, fmt.Sprintf("enabled=%v", req.Enabled))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "module": req.Module, "enabled": req.Enabled})
}

type MailAttachment struct {
	Kind  string `json:"kind"`
	ID    int32  `json:"id"`
	Count int64  `json:"count"`
}

func (s *Server) handleSendMail(w http.ResponseWriter, r *http.Request) {
	var req struct {
		TargetUID   int64            `json:"target_uid"`
		Title       string           `json:"title"`
		Content     string           `json:"content"`
		Attachments []MailAttachment `json:"attachments"`
		AdminURL    string           `json:"admin_url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32768)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "参数解析失败"})
		return
	}
	req.Title = strings.TrimSpace(req.Title)
	req.Content = strings.TrimSpace(req.Content)
	if req.Title == "" || req.Content == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "邮件标题和正文不能为空"})
		return
	}
	for _, a := range req.Attachments {
		if strings.TrimSpace(a.Kind) == "" || a.Count <= 0 {
			writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "附件格式非法（kind 必填且 count > 0）"})
			return
		}
	}
	targetLabel := "all"
	if req.TargetUID > 0 {
		targetLabel = fmt.Sprintf("uid:%d", req.TargetUID)
	}
	payload := map[string]any{
		"target_uid":  req.TargetUID,
		"title":       req.Title,
		"content":     req.Content,
		"attachments": req.Attachments,
	}
	status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/mail/send", payload)
	if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
		msg := fmt.Sprintf("飞鸽发奖失败: status=%d body=%s err=%v", status, respBody, err)
		s.addAudit("gm_mail_send", targetLabel, false, msg)
		writeJSON(w, http.StatusBadGateway, map[string]any{"ok": false, "error": msg})
		return
	}
	detail := fmt.Sprintf("title=%q attachments=%d resp=%s", req.Title, len(req.Attachments), respBody)
	s.addAudit("gm_mail_send", targetLabel, true, detail)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "message": "飞鸽邮件已投递 (" + targetLabel + ")", "response": respBody})
}

func (s *Server) handleBroadcast(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Content  string `json:"content"`
		AdminURL string `json:"admin_url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 8192)).Decode(&req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "参数解析失败"})
		return
	}
	req.Content = strings.TrimSpace(req.Content)
	if req.Content == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "公告内容不能为空"})
		return
	}
	status, respBody, err := s.callAdmin(req.AdminURL, s.opts.AdminSecret, "/admin/broadcast", map[string]any{
		"content": req.Content,
	})
	if err != nil || status >= 300 || !strings.Contains(respBody, `"code":0`) {
		msg := fmt.Sprintf("全服公告发送失败: status=%d body=%s err=%v", status, respBody, err)
		s.addAudit("gm_broadcast", "world", false, msg)
		writeJSON(w, http.StatusBadGateway, map[string]any{"ok": false, "error": msg})
		return
	}
	s.addAudit("gm_broadcast", "world", true, req.Content)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "message": "全服走马灯公告已发送", "response": respBody})
}

func (s *Server) probeNode(n Node) NodeWithStatus {
	res := NodeWithStatus{Node: n}
	if n.AgentURL == "" {
		res.Error = "未配置 AgentURL"
		return res
	}
	req, err := http.NewRequest(http.MethodGet, strings.TrimRight(n.AgentURL, "/")+"/agent/status", nil)
	if err != nil {
		res.Error = err.Error()
		return res
	}
	if n.AgentToken != "" {
		req.Header.Set("Authorization", "Bearer "+n.AgentToken)
	}
	c := &http.Client{Timeout: 3 * time.Second}
	resp, err := c.Do(req)
	if err != nil {
		res.Error = err.Error()
		return res
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		res.Error = fmt.Sprintf("HTTP %d", resp.StatusCode)
		return res
	}
	var st struct {
		ActiveVersions map[string]string `json:"active_versions"`
	}
	if json.NewDecoder(resp.Body).Decode(&st) == nil {
		res.Online = true
		res.ActiveVersions = st.ActiveVersions
	}
	return res
}

func (s *Server) handleListNodes(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	nodes := make([]Node, 0, len(s.nodes))
	for _, n := range s.nodes {
		nodes = append(nodes, n)
	}
	s.mu.Unlock()
	sort.Slice(nodes, func(i, j int) bool { return nodes[i].ID < nodes[j].ID })

	out := make([]NodeWithStatus, len(nodes))
	var wg sync.WaitGroup
	for i, n := range nodes {
		wg.Add(1)
		go func(idx int, node Node) {
			defer wg.Done()
			out[idx] = s.probeNode(node)
			out[idx].AgentToken = "" // mask secret in list response
			out[idx].AdminSecret = ""
		}(i, n)
	}
	wg.Wait()
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "nodes": out})
}

func (s *Server) handleSaveNode(w http.ResponseWriter, r *http.Request) {
	var n Node
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 8192)).Decode(&n); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "参数非法"})
		return
	}
	n.ID = strings.TrimSpace(n.ID)
	n.Role = strings.TrimSpace(n.Role)
	n.AgentURL = strings.TrimSpace(n.AgentURL)
	if n.ID == "" || n.Role == "" || n.AgentURL == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "节点 ID、角色和 AgentURL 必填"})
		return
	}
	if n.Name == "" {
		n.Name = n.ID
	}
	s.mu.Lock()
	s.nodes[n.ID] = n
	s.saveStateLocked()
	s.mu.Unlock()
	s.addAudit("node_save", n.ID, true, fmt.Sprintf("role=%s url=%s", n.Role, n.AgentURL))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "node": n})
}

func (s *Server) handleDeleteNode(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	s.mu.Lock()
	delete(s.nodes, id)
	s.saveStateLocked()
	s.mu.Unlock()
	s.addAudit("node_delete", id, true, "deleted")
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleListPackages(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	list := make([]Package, 0, len(s.pkgs))
	for _, p := range s.pkgs {
		list = append(list, p)
	}
	s.mu.Unlock()
	sort.Slice(list, func(i, j int) bool { return list[i].UploadedAt > list[j].UploadedAt })
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "packages": list})
}

func (s *Server) handleUploadPackage(w http.ResponseWriter, r *http.Request) {
	if err := r.ParseMultipartForm(256 << 20); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "上传表单解析失败: " + err.Error()})
		return
	}
	comp := strings.TrimSpace(r.FormValue("component"))
	ver := strings.TrimSpace(r.FormValue("version"))
	notes := strings.TrimSpace(r.FormValue("notes"))
	file, hdr, err := r.FormFile("file")
	if err != nil || comp == "" || ver == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "component、version 和文件必填"})
		return
	}
	defer file.Close()

	id := fmt.Sprintf("%s_%s_%d", comp, ver, time.Now().UnixNano()%100000)
	safeName := filepath.Base(hdr.Filename)
	dst := filepath.Join(s.opts.DataDir, "packages", id+"_"+safeName)
	out, err := os.Create(dst)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": err.Error()})
		return
	}
	hasher := sha256.New()
	n, copyErr := io.Copy(io.MultiWriter(out, hasher), file)
	closeErr := out.Close()
	if copyErr != nil || closeErr != nil {
		_ = os.Remove(dst)
		writeJSON(w, http.StatusInternalServerError, map[string]any{"ok": false, "error": "保存包文件失败"})
		return
	}
	pkg := Package{
		ID:         id,
		Component:  comp,
		Version:    ver,
		Filename:   safeName,
		SHA256:     hex.EncodeToString(hasher.Sum(nil)),
		Size:       n,
		Notes:      notes,
		UploadedAt: time.Now().Format("2006-01-02 15:04:05"),
		filePath:   dst,
	}
	s.mu.Lock()
	s.pkgs[id] = pkg
	s.saveStateLocked()
	s.mu.Unlock()
	s.addAudit("package_upload", id, true, fmt.Sprintf("%s@%s (%d bytes)", comp, ver, n))
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "package": pkg})
}

func (s *Server) handleDeletePackage(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	s.mu.Lock()
	if p, ok := s.pkgs[id]; ok {
		_ = os.Remove(p.filePath)
		delete(s.pkgs, id)
		s.saveStateLocked()
	}
	s.mu.Unlock()
	s.addAudit("package_delete", id, true, "deleted")
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

type DeployReq struct {
	NodeIDs   []string `json:"node_ids"`
	PackageID string   `json:"package_id"` // required for upload_only / deploy
	Action    string   `json:"action"`     // deploy | upload_only | reload | rollback | status
	Component string   `json:"component"`  // optional override for rollback
}

type NodeDeployResult struct {
	NodeID  string `json:"node_id"`
	OK      bool   `json:"ok"`
	Message string `json:"message"`
}

func (s *Server) handleDeploy(w http.ResponseWriter, r *http.Request) {
	var req DeployReq
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 16384)).Decode(&req); err != nil || len(req.NodeIDs) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "请至少选择一个目标服务器节点"})
		return
	}
	s.mu.Lock()
	var pkg Package
	var hasPkg bool
	if req.PackageID != "" {
		pkg, hasPkg = s.pkgs[req.PackageID]
	}
	targets := make([]Node, 0, len(req.NodeIDs))
	for _, id := range req.NodeIDs {
		if n, ok := s.nodes[id]; ok {
			targets = append(targets, n)
		}
	}
	s.mu.Unlock()

	if (req.Action == "deploy" || req.Action == "upload_only") && !hasPkg {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "指定的更新包不存在"})
		return
	}
	if len(targets) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{"ok": false, "error": "未找到有效目标节点"})
		return
	}

	results := make([]NodeDeployResult, len(targets))
	var wg sync.WaitGroup
	for i, n := range targets {
		wg.Add(1)
		go func(idx int, node Node) {
			defer wg.Done()
			results[idx] = s.executeOnNode(node, req, pkg, hasPkg)
		}(i, n)
	}
	wg.Wait()

	allOK := true
	for _, r := range results {
		if !r.OK {
			allOK = false
		}
	}
	s.addAudit("release_"+req.Action, strings.Join(req.NodeIDs, ","), allOK, fmt.Sprintf("pkg=%s", req.PackageID))
	writeJSON(w, http.StatusOK, map[string]any{"ok": allOK, "results": results})
}

func (s *Server) executeOnNode(node Node, req DeployReq, pkg Package, hasPkg bool) NodeDeployResult {
	base := strings.TrimRight(node.AgentURL, "/")
	if req.Action == "deploy" || req.Action == "upload_only" {
		if !hasPkg {
			return NodeDeployResult{NodeID: node.ID, OK: false, Message: "missing package"}
		}
		f, err := os.Open(pkg.filePath)
		if err != nil {
			return NodeDeployResult{NodeID: node.ID, OK: false, Message: "open package failed: " + err.Error()}
		}
		httpReq, err := http.NewRequest(http.MethodPost, base+"/agent/upload", f)
		if err != nil {
			f.Close()
			return NodeDeployResult{NodeID: node.ID, OK: false, Message: err.Error()}
		}
		httpReq.Header.Set("X-Component", pkg.Component)
		httpReq.Header.Set("X-Package-Version", pkg.Version)
		httpReq.Header.Set("X-Package-Filename", pkg.Filename)
		httpReq.Header.Set("X-Package-SHA256", pkg.SHA256)
		if node.AgentToken != "" {
			httpReq.Header.Set("Authorization", "Bearer "+node.AgentToken)
		}
		resp, err := s.client.Do(httpReq)
		f.Close()
		if err != nil {
			return NodeDeployResult{NodeID: node.ID, OK: false, Message: "上传至节点失败: " + err.Error()}
		}
		raw, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
		resp.Body.Close()
		if resp.StatusCode >= 300 {
			return NodeDeployResult{NodeID: node.ID, OK: false, Message: fmt.Sprintf("节点拒收(%d): %s", resp.StatusCode, strings.TrimSpace(string(raw)))}
		}
		if req.Action == "upload_only" {
			return NodeDeployResult{NodeID: node.ID, OK: true, Message: "仅下发包成功: " + strings.TrimSpace(string(raw))}
		}
	}

	comp := req.Component
	ver := ""
	if hasPkg {
		comp = pkg.Component
		ver = pkg.Version
	}
	if comp == "" {
		comp = node.Role
	}
	cmdBody, _ := json.Marshal(map[string]string{
		"action":    req.Action,
		"component": comp,
		"version":   ver,
	})
	httpReq, err := http.NewRequest(http.MethodPost, base+"/agent/command", bytes.NewReader(cmdBody))
	if err != nil {
		return NodeDeployResult{NodeID: node.ID, OK: false, Message: err.Error()}
	}
	httpReq.Header.Set("Content-Type", "application/json")
	if node.AgentToken != "" {
		httpReq.Header.Set("Authorization", "Bearer "+node.AgentToken)
	}
	resp, err := s.client.Do(httpReq)
	if err != nil {
		return NodeDeployResult{NodeID: node.ID, OK: false, Message: "执行远程命令失败: " + err.Error()}
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
	if resp.StatusCode >= 300 {
		return NodeDeployResult{NodeID: node.ID, OK: false, Message: fmt.Sprintf("命令失败(%d): %s", resp.StatusCode, strings.TrimSpace(string(raw)))}
	}
	return NodeDeployResult{NodeID: node.ID, OK: true, Message: strings.TrimSpace(string(raw))}
}

func (s *Server) handleAudit(w http.ResponseWriter, _ *http.Request) {
	s.mu.Lock()
	out := append([]AuditEntry(nil), s.audits...)
	s.mu.Unlock()
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "audits": out})
}
