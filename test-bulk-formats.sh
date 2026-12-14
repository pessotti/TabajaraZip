#!/bin/bash
# One-stream extraction for TAR, TAR + Gzip and 7z (plain, solid, AES with and without encrypted headers).
set -euo pipefail
cd "$(dirname "$0")"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/TabajaraBulkFormats.XXXXXX")"
trap 'chmod -R u+rwX "$test_dir"; rm -rf "$test_dir"' EXIT
export BULK_TEST_ROOT="$test_dir"
export TABAJARA_LOG_DIRECTORY="$test_dir/logs"
export REAL_7ZZ="${TABAJARA_7ZZ:-$PWD/Resources/Tools/7zz}"
python3 - <<'PY'
import os,pathlib,tarfile,subprocess,json
root=pathlib.Path(os.environ['BULK_TEST_ROOT']); seven=os.environ['REAL_7ZZ']; src=root/'src'
files={}
for n in range(2000):
    files[f'pasta {n%15}/ação[{n}]*.txt']='content:'+str(n)*(1+n%7)
files['zero.bin']=''; files['bin/run.sh']='#!/bin/sh\necho ok\n'
for path,data in files.items():
    f=src/path; f.parent.mkdir(parents=True,exist_ok=True); f.write_text(data,encoding='utf-8')
(src/'bin/run.sh').chmod(0o755); (src/'vazia').mkdir()
flat=root/'flat'; flat.mkdir()
for n in range(1500): (flat/f'raiz-{n}.txt').write_text('raiz:'+str(n))
(root/'manifest.json').write_text(json.dumps(files,ensure_ascii=False),encoding='utf-8')
# TAR members with ./ prefixes, as produced by `tar -C dir .`
with tarfile.open(root/'many.tar','w',format=tarfile.PAX_FORMAT) as t: t.add(src,arcname='.')
with tarfile.open(str(root/'many.tar.gz'),'w:gz') as t: t.add(src,arcname='.')
with tarfile.open(root/'flat.tar','w') as t:
    for f in sorted(flat.iterdir()): t.add(f,arcname=f.name)
def seven_zip(name,*args):
    subprocess.run([seven,'a','-bso0','-bsp0',*args,str(root/name),'.'],cwd=src,check=True,stdin=subprocess.DEVNULL)
seven_zip('many.7z','-ms=off')
seven_zip('solid.7z','-ms=on')
seven_zip('aes.7z','-psegredo')
seven_zip('aes-headers.7z','-psegredo','-mhe=on')
(root/'tool').write_text('#!/bin/sh\nprintf "%s\\n" "$1" >> "$BULK_TEST_ROOT/calls"\nif [ -n "${BULK_CORRUPT:-}" ] && [ "$1" = "x" ]; then exec python3 "$BULK_TEST_ROOT/corrupt.py" "$@"; fi\nexec "$REAL_7ZZ" "$@"\n')
(root/'tool').chmod(0o700)
(root/'corrupt.py').write_text("import os,sys,subprocess\np=subprocess.run([os.environ['REAL_7ZZ']]+sys.argv[1:],stdout=subprocess.PIPE)\nif p.returncode: sys.exit(p.returncode)\ndata=bytearray(p.stdout)\nif os.environ['BULK_CORRUPT']=='flip' and data: data[len(data)//2]^=1\nif os.environ['BULK_CORRUPT']=='truncate': data=data[:-1]\nsys.stdout.buffer.write(data)\n")
PY
export TABAJARA_7ZZ="$test_dir/tool"
swiftc -parse-as-library Sources/ArchiveEngine.swift Tests/BulkFormatsTests.swift -o "$test_dir/BulkFormatsTests" -module-cache-path "${TMPDIR:-/tmp}/zipdesk-module-cache"
"$test_dir/BulkFormatsTests"
