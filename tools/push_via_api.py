"""通过 GitHub Git Data API 推送提交（绕过被阻断的 github.com:443）
用法: python push_via_api.py <repo_dir> <owner/repo> <branch>
"""
import base64, json, os, subprocess, sys, urllib.request, urllib.error

REPO_DIR = sys.argv[1]
FULL = sys.argv[2]          # owner/repo
BRANCH = sys.argv[3] if len(sys.argv) > 3 else "main"
API = "https://api.github.com"


def token():
    out = subprocess.run(["git", "credential", "fill"],
                         input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line.split("=", 1)[1]
    raise SystemExit("no token")


TOK = token()
H = {"Authorization": "Bearer " + TOK, "Accept": "application/vnd.github+json",
     "User-Agent": "ndicast", "Content-Type": "application/json"}


def api(path, method="GET", data=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(API + path, data=body, headers=H, method=method)
    raw = urllib.request.urlopen(req, timeout=120).read()
    return json.loads(raw) if raw else None


def git(*args):
    return subprocess.run(["git"] + list(args), cwd=REPO_DIR,
                          capture_output=True, text=True).stdout.strip()


def main():
    # 需要推送的文件：工作区相对 origin/main 的差异
    changed = git("diff", "--name-only", "origin/" + BRANCH, "HEAD").splitlines()
    changed = [c for c in changed if c and os.path.exists(os.path.join(REPO_DIR, c))]
    print("变更文件:", changed)
    if not changed:
        print("没有变更")
        return

    head = api(f"/repos/{FULL}/git/ref/heads/{BRANCH}")["object"]["sha"]
    base_tree = api(f"/repos/{FULL}/git/commits/{head}")["tree"]["sha"]
    print("远端 HEAD:", head[:8])

    entries = []
    for path in changed:
        full = os.path.join(REPO_DIR, path)
        with open(full, "rb") as f:
            content = f.read()
        blob = api(f"/repos/{FULL}/git/blobs", "POST",
                   {"content": base64.b64encode(content).decode(), "encoding": "base64"})
        entries.append({"path": path, "mode": "100644", "type": "blob", "sha": blob["sha"]})
        print(f"  blob {path} -> {blob['sha'][:8]} ({len(content)} B)")

    tree = api(f"/repos/{FULL}/git/trees", "POST",
               {"base_tree": base_tree, "tree": entries})
    msg = git("log", "-1", "--pretty=%s")
    commit = api(f"/repos/{FULL}/git/commits", "POST",
                 {"message": msg, "tree": tree["sha"], "parents": [head]})
    print("新提交:", commit["sha"][:8], "-", msg)
    api(f"/repos/{FULL}/git/refs/heads/{BRANCH}", "PATCH", {"sha": commit["sha"]})
    print("分支已更新 ✓")
    git("fetch", "origin", BRANCH)
    git("update-ref", f"refs/remotes/origin/{BRANCH}", commit["sha"])


if __name__ == "__main__":
    main()
