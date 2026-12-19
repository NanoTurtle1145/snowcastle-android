#!/bin/bash
# fix-lfs.sh — 把 repo 树里 "只 checkout 了 Git LFS 指针" 的文件替换成真实内容
# 原理: 读取指针文件的 oid/size + 最近祖先目录的 .lfsconfig url，走 LFS batch API 下载
set -u
SRC="${ANDROID_SRC:-$HOME/项目/android/lineage-24}"
export https_proxy="${https_proxy:-http://127.0.0.1:7890}" http_proxy="${http_proxy:-http://127.0.0.1:7890}"
cd "$SRC" || exit 1
echo "== 扫描 LFS 指针文件（约 1~2 分钟）..."
mapfile -t PTRS < <(grep -rIl --exclude-dir=.git --exclude-dir=out --exclude-dir=.repo \
  "git-lfs.github.com/spec/v1" . 2>/dev/null)
echo "== 找到 ${#PTRS[@]} 个指针文件"
[ ${#PTRS[@]} -eq 0 ] && exit 0
python3 - "${PTRS[@]}" <<'PY'
import json, os, subprocess, sys, urllib.request
paths = sys.argv[1:]
proxy = os.environ.get("https_proxy", "")
opener = urllib.request.build_opener(urllib.request.ProxyHandler({"https": proxy, "http": proxy}) if proxy else urllib.request.ProxyHandler({}))
def sh(*a):
    return subprocess.run(a, capture_output=True, text=True).stdout

def lfs_url(path):
    d = os.path.dirname(os.path.abspath(path))
    while True:
        cfg = os.path.join(d, ".lfsconfig")
        if os.path.isfile(cfg):
            for line in open(cfg, errors="replace"):
                if "url" in line and "=" in line:
                    return line.split("=", 1)[1].strip().strip('"')
        nd = os.path.dirname(d)
        if nd == d:
            return None
        d = nd

def fetch(path):
    txt = open(path, errors="replace").read()
    oid = size = None
    for line in txt.splitlines():
        if line.startswith("oid sha256:"):
            oid = line.split(":", 1)[1].strip()
        elif line.startswith("size "):
            size = int(line.split()[1])
    if not oid or not size:
        print("  跳过(非指针):", path); return False
    url = lfs_url(path) or "https://github.com/LineageOS/UNKNOWN.git/info/lfs"
    body = json.dumps({"operation": "download", "transfers": ["basic"],
                       "objects": [{"oid": oid, "size": size}]}).encode()
    req = urllib.request.Request(url.rstrip("/") + "/objects/batch", data=body,
        headers={"Accept": "application/vnd.git-lfs+json",
                 "Content-Type": "application/vnd.git-lfs+json"})
    try:
        resp = json.loads(opener.open(req, timeout=60).read())
        obj = resp["objects"][0]
        href = obj["actions"]["download"]["href"]
    except Exception as e:
        print("  失败(batch):", path, e); return False
    tmp = path + ".lfs-tmp"
    try:
        with opener.open(href, timeout=120) as r, open(tmp, "wb") as f:
            while True:
                b = r.read(1 << 20)
                if not b:
                    break
                f.write(b)
    except Exception as e:
        print("  失败(下载):", path, e)
        try: os.unlink(tmp)
        except OSError: pass
        return False
    import hashlib
    h = hashlib.sha256(open(tmp, "rb").read()).hexdigest()
    if h != oid:
        print("  失败(sha 不符):", path); os.unlink(tmp); return False
    os.replace(tmp, path)
    print("  OK", path, size)
    return True

ok = 0
for p in paths:
    print("==", p)
    if fetch(p):
        ok += 1
print(f"== 完成 {ok}/{len(paths)}")
PY
