package main

import (
	"crypto/subtle"
	"fmt"
	"html/template"
	"log"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

const (
	appName       = "NDI OpenVPN Manager"
	appVersion    = "1.0.0"
	listScript    = "/opt/openvpn-manager/scripts/list-clients.sh"
	createScript  = "/opt/openvpn-manager/scripts/create-client.sh"
	revokeScript  = "/opt/openvpn-manager/scripts/revoke-client.sh"
	disableScript = "/opt/openvpn-manager/scripts/disable-client.sh"
	enableScript  = "/opt/openvpn-manager/scripts/enable-client.sh"
	configDir     = "/etc/openvpn/client-configs/files"
	statusLogFile = "/var/log/openvpn-status.log"
	auditLogFile  = "/var/log/openvpn-manager.log"
	backupDir     = "/opt/openvpn-manager/backups"
	listenAddr     = ":80"
)

type User struct{ Name, Status string }
type ConnectedClient struct{ CommonName, RealIP, VPNIP, Connected string }
type AuditLine struct{ Line string }

type PageData struct {
	AppName, AppVersion string
	Users               []User
	Connected           []ConnectedClient
	Audit               []AuditLine
	TotalUsers          int
	ActiveUsers         int
	DisabledUsers       int
	ConnectedUsers      int
	Error, Info         string
	Year                int
}

var page = template.Must(template.New("page").Parse(`
<!doctype html><html><head><meta charset="utf-8"><title>{{.AppName}}</title>
<style>
body{font-family:Arial,sans-serif;margin:40px;background:#f7f7f7;color:#222}.box{background:white;padding:28px;border-radius:12px;max-width:1150px;margin:auto;box-shadow:0 2px 12px #ddd}.header{display:flex;justify-content:space-between;align-items:flex-start;gap:20px}.brand{font-size:13px;letter-spacing:2px;font-weight:bold;color:#555;margin-bottom:6px}h1{margin:0;font-size:30px}.subtitle{color:#777;margin-top:6px}h2{margin-top:32px}.cards{display:grid;grid-template-columns:repeat(4,1fr);gap:14px;margin-top:26px}.card{background:#fafafa;border:1px solid #eee;border-radius:10px;padding:18px}.card-title{color:#666;font-size:13px;margin-bottom:8px}.card-value{font-size:32px;font-weight:bold}table{width:100%;border-collapse:collapse;margin-top:14px}th,td{text-align:left;padding:12px;border-bottom:1px solid #eee}input{padding:10px;width:260px}button,a.btn{padding:9px 14px;border:0;border-radius:6px;background:#222;color:white;text-decoration:none;cursor:pointer;font-size:14px}.danger{background:#b00020}.warn{background:#9a6700}.success{background:#137333}.backup{background:#555}.ok{color:green}.bad{color:#b00020}.msg{margin-top:16px;padding:10px;border-radius:6px;background:#eee}.muted{color:#777}.topbar{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin-top:24px}.actions{display:flex;gap:6px;align-items:center;flex-wrap:wrap}.audit{font-family:monospace;font-size:13px;white-space:pre-wrap;background:#fafafa;padding:12px;border-radius:6px;border:1px solid #eee}.footer{margin-top:34px;padding-top:18px;border-top:1px solid #eee;color:#777;font-size:13px;line-height:1.7;text-align:center}@media(max-width:850px){.cards{grid-template-columns:repeat(2,1fr)}}@media(max-width:520px){body{margin:12px}.cards{grid-template-columns:1fr}}
</style></head><body><div class="box">
<div class="header"><div><div class="brand">NDI</div><h1>{{.AppName}}</h1><div class="subtitle">Community Edition</div></div><div class="subtitle">v{{.AppVersion}}</div></div>
{{if .Error}}<div class="msg bad">{{.Error}}</div>{{end}}{{if .Info}}<div class="msg ok">{{.Info}}</div>{{end}}
<div class="cards"><div class="card"><div class="card-title">Total users</div><div class="card-value">{{.TotalUsers}}</div></div><div class="card"><div class="card-title">Active users</div><div class="card-value">{{.ActiveUsers}}</div></div><div class="card"><div class="card-title">Connected</div><div class="card-value">{{.ConnectedUsers}}</div></div><div class="card"><div class="card-title">Disabled</div><div class="card-value">{{.DisabledUsers}}</div></div></div>
<div class="topbar"><form method="post" action="/create"><input name="username" placeholder="new-user-name" required><button type="submit">Add User</button></form><form method="post" action="/backup"><button class="backup" type="submit">Download Backup</button></form></div>
<h2>Connected Clients</h2><table><tr><th>User</th><th>Real IP</th><th>VPN IP</th><th>Connected Since</th></tr>{{range .Connected}}<tr><td>{{.CommonName}}</td><td>{{.RealIP}}</td><td>{{.VPNIP}}</td><td>{{.Connected}}</td></tr>{{else}}<tr><td colspan="4" class="muted">No connected clients</td></tr>{{end}}</table>
<h2>Users</h2><table><tr><th>User</th><th>Status</th><th>Actions</th></tr>{{range .Users}}<tr><td>{{.Name}}</td><td>{{.Status}}</td><td><div class="actions">{{if eq .Status "ACTIVE"}}<a class="btn" href="/download?user={{.Name}}">Download</a><form method="post" action="/disable"><input type="hidden" name="username" value="{{.Name}}"><button class="warn" type="submit">Disable</button></form><form method="post" action="/revoke"><input type="hidden" name="username" value="{{.Name}}"><button class="danger" type="submit" onclick="return confirm('Revoke and remove {{.Name}}?')">Revoke</button></form>{{else if eq .Status "DISABLED"}}<a class="btn" href="/download?user={{.Name}}">Download</a><form method="post" action="/enable"><input type="hidden" name="username" value="{{.Name}}"><button class="success" type="submit">Enable</button></form><form method="post" action="/revoke"><input type="hidden" name="username" value="{{.Name}}"><button class="danger" type="submit" onclick="return confirm('Revoke and remove {{.Name}}?')">Revoke</button></form>{{end}}</div></td></tr>{{else}}<tr><td colspan="3" class="muted">No users found</td></tr>{{end}}</table>
<h2>Audit Log</h2><div class="audit">{{range .Audit}}{{.Line}}
{{else}}No audit log yet{{end}}</div>
<div class="footer"><strong>{{.AppName}} v{{.AppVersion}}</strong><br>Powered by OpenVPN Community Edition<br>© {{.Year}} NDI Bilişim Danışmanlık Hizmetleri. All rights reserved.</div>
</div></body></html>`))

func audit(r *http.Request, action, detail string) { ip, _, _ := net.SplitHostPort(r.RemoteAddr); if ip == "" { ip = r.RemoteAddr }; line := fmt.Sprintf("%s | ip=%s | action=%s | detail=%s\n", time.Now().Format(time.RFC3339), ip, action, detail); if f, err := os.OpenFile(auditLogFile, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600); err == nil { defer f.Close(); _, _ = f.WriteString(line) }; log.Print(strings.TrimSpace(line)) }
func cleanRealIP(s string) string { for _, p := range []string{"tcp4-server:", "tcp6-server:", "udp4-server:", "udp6-server:"} { s = strings.TrimPrefix(s, p) }; return s }
func basicAuth(next http.HandlerFunc) http.HandlerFunc { user, pass := os.Getenv("OVPN_UI_USER"), os.Getenv("OVPN_UI_PASS"); if user == "" || pass == "" { log.Fatal("OVPN_UI_USER and OVPN_UI_PASS must be set") }; return func(w http.ResponseWriter, r *http.Request) { u, p, ok := r.BasicAuth(); if !ok || subtle.ConstantTimeCompare([]byte(u), []byte(user)) != 1 || subtle.ConstantTimeCompare([]byte(p), []byte(pass)) != 1 { w.Header().Set("WWW-Authenticate", `Basic realm="OpenVPN Manager"`); http.Error(w, "Unauthorized", http.StatusUnauthorized); return }; next(w, r) } }
func validUsername(s string) bool { if s == "" { return false }; for _, r := range s { if !(r >= 'a' && r <= 'z') && !(r >= 'A' && r <= 'Z') && !(r >= '0' && r <= '9') && r != '.' && r != '_' && r != '-' { return false } }; return true }
func runScript(script string, args ...string) error { cmd := exec.Command(script, args...); out, err := cmd.CombinedOutput(); if err != nil { return fmt.Errorf("%s: %s", err, string(out)) }; return nil }
func listUsers() ([]User, error) { out, err := exec.Command(listScript).CombinedOutput(); if err != nil { return nil, fmt.Errorf("%s: %s", err, string(out)) }; var users []User; for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") { fields := strings.Fields(line); if len(fields) >= 2 { users = append(users, User{Name: fields[0], Status: fields[1]}) } }; return users, nil }
func connectedClients() []ConnectedClient { out, err := os.ReadFile(statusLogFile); if err != nil { return nil }; lines := strings.Split(string(out), "\n"); var clients []ConnectedClient; classic := false; for _, raw := range lines { line := strings.TrimSpace(raw); if line == "" { continue }; if strings.HasPrefix(line, "CLIENT_LIST,") { parts := strings.Split(line, ","); if len(parts) >= 9 { clients = append(clients, ConnectedClient{parts[1], cleanRealIP(parts[2]), parts[3], parts[7]}) }; continue }; if strings.HasPrefix(line, "Common Name,Real Address") { classic = true; continue }; if strings.HasPrefix(line, "ROUTING TABLE") || strings.HasPrefix(line, "GLOBAL STATS") { classic = false; continue }; if classic { parts := strings.Split(line, ","); if len(parts) >= 5 { clients = append(clients, ConnectedClient{parts[0], cleanRealIP(parts[1]), "", parts[4]}) } } }; return clients }
func auditLines() []AuditLine { out, err := os.ReadFile(auditLogFile); if err != nil { return nil }; lines := strings.Split(strings.TrimSpace(string(out)), "\n"); start := 0; if len(lines) > 20 { start = len(lines) - 20 }; var result []AuditLine; for _, l := range lines[start:] { if strings.TrimSpace(l) != "" { result = append(result, AuditLine{l}) } }; return result }
func countUsers(users []User) (int, int, int) { total, active, disabled := len(users), 0, 0; for _, u := range users { if u.Status == "ACTIVE" { active++ } else if u.Status == "DISABLED" { disabled++ } }; return total, active, disabled }
func index(w http.ResponseWriter, r *http.Request) { users, err := listUsers(); connected := connectedClients(); total, active, disabled := countUsers(users); data := PageData{appName, appVersion, users, connected, auditLines(), total, active, disabled, len(connected), r.URL.Query().Get("error"), r.URL.Query().Get("info"), time.Now().Year()}; if err != nil { data.Error = err.Error() }; _ = page.Execute(w, data) }
func create(w http.ResponseWriter, r *http.Request) { username := strings.TrimSpace(r.FormValue("username")); if !validUsername(username) { audit(r, "create_failed", "invalid_username="+username); http.Redirect(w, r, "/?error=Invalid username", http.StatusSeeOther); return }; if err := runScript(createScript, username); err != nil { audit(r, "create_failed", username+" error="+err.Error()); http.Redirect(w, r, "/?error="+template.URLQueryEscaper(err.Error()), http.StatusSeeOther); return }; audit(r, "create_user", username); http.Redirect(w, r, "/?info=User created: "+username, http.StatusSeeOther) }
func disable(w http.ResponseWriter, r *http.Request) { username := strings.TrimSpace(r.FormValue("username")); if !validUsername(username) { audit(r, "disable_failed", "invalid_username="+username); http.Redirect(w, r, "/?error=Invalid username", http.StatusSeeOther); return }; if err := runScript(disableScript, username); err != nil { audit(r, "disable_failed", username+" error="+err.Error()); http.Redirect(w, r, "/?error="+template.URLQueryEscaper(err.Error()), http.StatusSeeOther); return }; audit(r, "disable_user", username); http.Redirect(w, r, "/?info=User disabled: "+username, http.StatusSeeOther) }
func enable(w http.ResponseWriter, r *http.Request) { username := strings.TrimSpace(r.FormValue("username")); if !validUsername(username) { audit(r, "enable_failed", "invalid_username="+username); http.Redirect(w, r, "/?error=Invalid username", http.StatusSeeOther); return }; if err := runScript(enableScript, username); err != nil { audit(r, "enable_failed", username+" error="+err.Error()); http.Redirect(w, r, "/?error="+template.URLQueryEscaper(err.Error()), http.StatusSeeOther); return }; audit(r, "enable_user", username); http.Redirect(w, r, "/?info=User enabled: "+username, http.StatusSeeOther) }
func revoke(w http.ResponseWriter, r *http.Request) { username := strings.TrimSpace(r.FormValue("username")); if !validUsername(username) { audit(r, "revoke_failed", "invalid_username="+username); http.Redirect(w, r, "/?error=Invalid username", http.StatusSeeOther); return }; if err := runScript(revokeScript, username); err != nil { audit(r, "revoke_failed", username+" error="+err.Error()); http.Redirect(w, r, "/?error="+template.URLQueryEscaper(err.Error()), http.StatusSeeOther); return }; audit(r, "revoke_user", username); http.Redirect(w, r, "/?info=User revoked and removed: "+username, http.StatusSeeOther) }
func download(w http.ResponseWriter, r *http.Request) { username := strings.TrimSpace(r.URL.Query().Get("user")); if !validUsername(username) { audit(r, "download_failed", "invalid_username="+username); http.Error(w, "Invalid username", http.StatusBadRequest); return }; file := filepath.Join(configDir, username+".ovpn"); if _, err := os.Stat(file); err != nil { audit(r, "download_failed", username+" config_not_found"); http.Error(w, "Config not found", http.StatusNotFound); return }; audit(r, "download_config", username); w.Header().Set("Content-Disposition", `attachment; filename="`+username+`.ovpn"`); http.ServeFile(w, r, file) }
func backup(w http.ResponseWriter, r *http.Request) { _ = os.MkdirAll(backupDir, 0700); filename := "openvpn-backup-" + time.Now().Format("20060102-150405") + ".tar.gz"; fullPath := filepath.Join(backupDir, filename); cmd := exec.Command("tar", "-czf", fullPath, "/etc/openvpn/easy-rsa", "/etc/openvpn/server", "/etc/openvpn/client-configs", "/opt/openvpn-manager/scripts", "/opt/openvpn-manager/configs", "/opt/openvpn-manager/disabled-users.txt", "/etc/systemd/system/openvpn-manager.service"); out, err := cmd.CombinedOutput(); if err != nil { audit(r, "backup_failed", string(out)); http.Redirect(w, r, "/?error="+template.URLQueryEscaper(err.Error()+": "+string(out)), http.StatusSeeOther); return }; audit(r, "backup_download", filename); w.Header().Set("Content-Disposition", `attachment; filename="`+filename+`"`); http.ServeFile(w, r, fullPath) }
func main() { http.HandleFunc("/", basicAuth(index)); http.HandleFunc("/create", basicAuth(create)); http.HandleFunc("/disable", basicAuth(disable)); http.HandleFunc("/enable", basicAuth(enable)); http.HandleFunc("/revoke", basicAuth(revoke)); http.HandleFunc("/download", basicAuth(download)); http.HandleFunc("/backup", basicAuth(backup)); log.Println("OpenVPN Manager listening on", listenAddr); log.Fatal(http.ListenAndServe(listenAddr, nil)) }
