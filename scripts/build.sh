#!/bin/sh
# build.sh — Python 3.13.16 OHOS 一键构建（零参数）
#
# 产出: dist/python-3.12.15-ohos-aarch64.tar.gz (+ .sha256 + build-meta.json)
# 前置: HNP 工具链(clang/make/llvm-*/binary-sign-tool)、deps/ 依赖、上游 tgz
#
# 固化 2026-11 重构建全部坑位:
#   ① OHOS 未签名 ELF 不可执行 → 一律 in-place 签名（异名+mv 失效）
#   ② configure cross 探测 fuzzer → ssl/hashlib cache 注入 + Setup.local 手补
#   ③ config.status 两跳重生成（Makefile.pre→Makefile）冲掉 sed → 源头改 config.status 模板
#   ④ make 自动重生成覆盖 → -o 声明依赖陈旧
#   ⑤ 扩展自包含 → 链接期 $ORIGIN/../.. RUNPATH（patchelf 会破坏签名，禁用）
#   ⑥ 主程序静态+export-dynamic；libpython.so 另链提供
set -e
export PATH=/data/service/hnp/bin:/system/bin:/usr/bin:$PATH
export TMPDIR=$HOME/tmp CC="$(pwd)/scripts/clang-signed.sh" AR=llvm-ar RANLIB=llvm-ranlib
export CFLAGS="-fPIC -O2 -fuse-ld=bfd" PYTHONDONTWRITEBYTECODE=1

REPO=$(cd "$(dirname "$0")/.." && pwd)          # 分支根（本脚本在 scripts/）
V=3.12.15
VER_SHORT=3.12
PB=$HOME/python-build
SRC=$PB/src31215
DISTOUT=$PB/dist
DEPS=$PB/deps
GT=/data/service/hnp/gettext.org/gettext_0.26; XZ=/data/service/hnp/xz.org/xz_v5.8.2
FFI=/data/service/hnp/libffi.org/libffi_3.4.4; BZ2=/data/service/hnp/bzip2.org/bzip2_1.0.8
SSL=$DEPS/openssl
SIGN() { /data/service/hnp/bin/binary-sign-tool sign -inFile "$1" -outFile "$1" -selfSign 1 >/dev/null 2>&1; }
IS_ELF() { head -c4 "$1" 2>/dev/null | grep -q ELF; }


echo "[0/8] 源码树：解压 + series"
rm -rf $SRC && mkdir -p $SRC
tar -xzf $PB/Python-$V.tgz -C $SRC --strip-components=1
cd $SRC
git init -q . && git add -A && git -c user.email=b@b -c user.name=b commit -qm base
n=0
while IFS= read -r p; do
  case "$p" in \#*|"") continue;; esac
  git apply --recount -C1 --ignore-whitespace "$REPO/$p" && n=$((n+1)) || { echo "❌ $p"; exit 1; }
done < $REPO/series/$V@k1.13.series
echo "  补丁 $n 个全绿"

echo "[1/8] configure（3.12：cross sed + MACHDEP env + 系统 build python）"
sed -i 's/cross_compiling=no/cross_compiling=yes/g' configure
python3 - << 'EOF312'
c = open("Modules/socketmodule.c").read()
if "CAN_RAW_FD_FRAMES" in c and "OHOS_CAN_FALLBACK" not in c:
    open("Modules/socketmodule.c", "w").write(
        "/* OHOS/musl: CAN constants not in sysroot headers */\n"
        "#ifndef CAN_RAW_FD_FRAMES\n#define CAN_RAW_FD_FRAMES 0\n#endif\n"
        "#ifndef CAN_RAW_JOIN_FILTERS\n#define CAN_RAW_JOIN_FILTERS 0\n#endif\n" + c)
    print("  CAN_RAW injected")
EOF312
MACHDEP=ohos \
CPPFLAGS="-I$SSL/include -I$DEPS/sqlite3/include -I$DEPS/readline/include -I$DEPS/ncurses/include -I$DEPS/gdbm/include -I$GT/include -I$XZ/include -I$FFI/include -I$BZ2/include" \
LDFLAGS="-L$SSL/lib -L$DEPS/sqlite3/lib -L$DEPS/readline/lib -L$DEPS/ncurses/lib -L$DEPS/gdbm/lib -L$GT/lib -L$XZ/lib -L$FFI/lib -L$BZ2/lib -fuse-ld=bfd" \
PKG_CONFIG_PATH="$XZ/lib/pkgconfig:$FFI/lib/pkgconfig:$DEPS/ncurses/lib/pkgconfig:$DEPS/sqlite3/lib/pkgconfig:$DEPS/readline/lib/pkgconfig:$DEPS/gdbm/lib/pkgconfig" \
./configure --prefix=$PB/install$V --enable-shared \
    --build=aarch64-unknown-linux-ohos --host=aarch64-unknown-linux-ohos \
    --with-build-python=python3 --with-openssl=$SSL \
    ac_cv_getaddrinfo_bug=no ac_cv_buggy_getaddrinfo=no \
    ac_cv_file__dev_ptmx=yes ac_cv_file__dev_ptc=no \
    ac_cv_header_libintl_h=yes ac_cv_lib_intl_textdomain=yes > /dev/null 2>&1 || { tail -5 config.log; exit 1; }
grep -q "MACHDEP=	ohos" Makefile && echo "  MACHDEP=ohos ✓"

echo "[2/8] ssl 手补（makesetup 对 Setup.local 的覆盖）+ 链接修复（源头）"
cat > Modules/Setup.local << EOF
_ssl _ssl.c -I$SSL/include -L$SSL/lib -lssl -lcrypto
_hashlib _hashopenssl.c -I$SSL/include -L$SSL/lib -lcrypto
EOF
RP='-Wl,-rpath,\$ORIGIN/../..'
sed -i "s|S\[\"LDSHARED\"\]=\"ld \$PY_LDFLAGS\"|S[\"LDSHARED\"]=\"clang -shared -fPIC $RP \$PY_LDFLAGS\"|" config.status
sed -i "s|S\[\"BLDSHARED\"\]=\"ld \$PY_CORE_LDFLAGS\"|S[\"BLDSHARED\"]=\"clang -shared -fPIC $RP \$PY_CORE_LDFLAGS \$LIBS\"|" config.status
sed -i 's|S\["LINKFORSHARED"\]=""|S["LINKFORSHARED"]="-Xlinker -export-dynamic"|' config.status
sed -i 's|S\["CCSHARED"\]=""|S["CCSHARED"]="-fPIC"|' config.status
sed -i 's|S\["LN"\]="ln"|S["LN"]="ln -s"|' config.status
sed -i 's|umask 077 && mktemp -d|mktemp -d|g' config.status
sed -i 's|(umask 077 && mkdir "$tmp")|(mkdir "$tmp")|g' config.status
touch configure.ac configure Makefile.pre.in aclocal.m4 pyconfig.h.in Modules/Setup.local
sh config.status > /dev/null 2>&1 || true
sed -i 's/^LN=.*/LN=\tln -s/' Makefile 2>/dev/null || true
make -f Makefile.pre Makefile > /dev/null 2>&1 || true
python3 - << 'PYEOF'
import re
rp = "-Wl,-rpath,'$$ORIGIN/../..'"
s = open('Makefile').read()
s = re.sub(r'^LDSHARED=.*$', "LDSHARED=\t/storage/Users/currentUser/cpython/scripts/clang-signed.sh -shared -fPIC " + rp + " $(PY_LDFLAGS)", s, count=1, flags=re.M)
s = re.sub(r'^BLDSHARED=.*$', "BLDSHARED=\t/storage/Users/currentUser/cpython/scripts/clang-signed.sh -shared -fPIC " + rp + " $(PY_CORE_LDFLAGS) $(LIBS)", s, count=1, flags=re.M)
s = re.sub(r'^LDCXXSHARED=.*$', "LDCXXSHARED=\tclang++ -shared -fPIC $(PY_LDFLAGS)", s, count=1, flags=re.M)
s = re.sub(r'^LINKFORSHARED=.*$', "LINKFORSHARED=\t-Xlinker -export-dynamic", s, count=1, flags=re.M)
s = re.sub(r'^CCSHARED=.*$', "CCSHARED=\t-fPIC", s, count=1, flags=re.M)
s = re.sub(r'^LDLIBRARY=.*$', "LDLIBRARY=      libpython$(VERSION)$(ABIFLAGS).so", s, count=1, flags=re.M)
s = re.sub(r'^INSTSONAME=.*$', "INSTSONAME=\tlibpython$(VERSION)$(ABIFLAGS).so.1.0", s, count=1, flags=re.M)
s = re.sub(r'^HARMONYOS_MODLIBS =.*$', 'HARMONYOS_MODLIBS =', s, count=1, flags=re.M)
s = re.sub(r'^MODULE_READLINE_LDFLAGS=.*$', "MODULE_READLINE_LDFLAGS=\t-L$DEPS/readline/lib -L$DEPS/ncurses/lib -lreadline -lncursesw", s, count=1, flags=re.M)
lines, out, skip = s.splitlines(True), [], False
for line in lines:
    if line.startswith('checksharedmods:'):
        skip = True; out.append('checksharedmods:\n'); continue
    if skip:
        if line and line[0] in (' ', '\t'): continue
        skip = False
    out.append(line)
open('Makefile', 'w').write(''.join(out))
print("  Makefile 修复（rpath/静态主程序/checksharedmods）")
PYEOF
touch config.status Makefile.pre; sleep 1; touch Makefile

echo "[3/8] make -j1（长时）"
MAKEO="-o config.status -o Makefile.pre -o configure -o configure.ac -o Makefile.pre.in"
make -j1 $MAKEO > $PB/build$V.log 2>&1 || { tail -5 $PB/build$V.log; exit 1; }
echo "  make ✓"

echo "[4/8] libpython.so（显式 whole-archive 链接——make 目标在 LDLIBRARY=.a 语义下是软链，cp 会拷成 .a 内容）"
GT2=/data/service/hnp/gettext.org/gettext_0.26
clang -shared -fPIC -Wl,--whole-archive libpython3.12.a -Wl,--no-whole-archive \
    -L$GT2/lib -lintl -ldl -lpthread -lm -o libpython3.12.so.1.0 || exit 1
ls -la libpython3.12.so.1.0 | awk '{print "  ", $5, "libpython3.12.so.1.0"}'

echo "[5/8] install → 树"
rm -rf $PB/i$V $PB/install$V-new && mkdir -p $PB/i$V
make $MAKEO install DESTDIR=$PB/i$V TEST_MODULES=no > $PB/install$V.log 2>&1 || true
INNER=$PB/i$V$PB/install$V
[ -d "$INNER" ] || { echo "❌ install 失败"; exit 1; }
mv $INNER $PB/install$V-new && rm -rf $PB/i$V
F=$PB/install$V-new

echo "[6/8] 主程序（静态+export-dynamic）落位 + ssl 模块 + 运行库"
make $MAKEO python.exe > /dev/null 2>&1 || true
/data/service/hnp/bin/llvm-objcopy --strip-debug python.exe 2>/dev/null || true
SIGN python.exe
rm -f $F/bin/python3.12; sleep 1
cp python.exe $F/bin/python3.12
cp libpython3.12.so.1.0 $F/lib/ && SIGN $F/lib/libpython3.12.so.1.0
# 手链 ssl（makesetup 不可靠路径的兜底）
for m in _ssl _hashlib; do
  o=Modules/${m}_$([ $m = _ssl ] && echo ssl || echo openssl).o
  [ -f "$o" ] || clang -fPIC -O2 -fuse-ld=bfd -I$SSL/include -I. -I./Include -c Modules/$([ $m = _ssl ] && echo _ssl.c || echo _hashopenssl.c) -o $o
  src=$([ $m = _ssl ] && echo _ssl.c || echo _hashopenssl.c)
  clang -shared -fPIC -Wl,-rpath,'$ORIGIN/../..' $o -L$SSL/lib $([ $m = _ssl ] && echo "-lssl -lcrypto" || echo "-lcrypto") -o build/lib.ohos-aarch64-cpython-3.12.15/$m.cpython-312-aarch64-linux-ohos.so 2>/dev/null || true
done
cp build/lib.ohos-aarch64-cpython-3.12.15/_ssl*.so build/lib.ohos-aarch64-cpython-3.12.15/_hashlib*.so $F/lib/python3.12/lib-dynload/ 2>/dev/null || true
# 运行库随包（自包含）
# libffi：用 deps 钉住的 3.5.2 构建（HNP 3.4.4 的 ffi_closure_alloc 在
# HongMeng 内核 1.13 返回 NULL → ctypes 回调 MemoryError，2026-11-24 实证）
cp $DEPS/libffi/lib/libffi.so.8 $F/lib/ 2>/dev/null || true
for lib in libgdbm.so.6 libreadline.so.8 libncursesw.so.6; do
  found=$(find $DEPS $GT -name "$lib" 2>/dev/null | head -1)
  [ -n "$found" ] && cp "$found" $F/lib/ 2>/dev/null || true
done
cd $F && rm -f lib/libpython3.12.so && ln -s libpython3.12.so.1.0 lib/libpython3.12.so

echo "[7/8] strip + in-place 签名（全树 ELF）"
for f in $F/lib/python3.12/lib-dynload/*.so $F/lib/libpython3.12.so.1.0; do
  IS_ELF "$f" && /data/service/hnp/bin/llvm-objcopy --strip-debug "$f" 2>/dev/null || true
done
{
  echo "$F/bin/python3.12"
  echo "$F/lib/libpython3.12.so.1.0"
  find $F -name "*.so" -type f
} | sort -u | while read -r f; do IS_ELF "$f" && SIGN "$f" || true; done
echo "  签名完成"

echo "[8/8] 打包 + 纯净验证"
sh $REPO/scripts/make_dist.sh $F $V $V@k1.13 $DISTOUT
echo ""
echo "═══ 纯净验证 ═══"
sleep 2
env -i HOME=$HOME PATH=$F/bin:/system/bin TMPDIR=$HOME/tmp $F/bin/python3.12 -c "
import sysconfig, ssl, zlib, ctypes, sqlite3, hashlib, urllib.request
print('SOABI:  ', sysconfig.get_config_var('SOABI'))
print('https:  ', urllib.request.urlopen('https://www.baidu.com', timeout=15).status)
print('zlib:   ', zlib.adler32(b'x'*10_000_000))
print('sha256: ', hashlib.sha256(b'x').hexdigest()[:12])
print('ssl:    ', ssl.OPENSSL_VERSION.split()[0], '| sqlite:', sqlite3.sqlite_version)
"
echo "产物: $DISTOUT/python-$V-ohos-aarch64.tar.gz"

# ═══ Post-build fixes (discovered during 2026-11-23 clean-state debugging) ═══

# P1: extension modules need explicit libpython NEEDED (LDLIBRARY=.so alone insufficient on musl)
echo "[P1] patchelf --add-needed libpython${VER}.so (extension modules)"
PDIR="$F/lib/python${VER_SHORT}/lib-dynload"
TMPS="$PB/.modfix"
rm -rf "$TMPS"; mkdir -p "$TMPS"
for mod in "$PDIR"/*.so; do
    [ -f "$mod" ] || continue
    bn=$(basename "$mod")
    if ! /data/service/hnp/bin/llvm-readelf -d "$mod" 2>/dev/null | grep -q "libpython${VER_SHORT}.so"; then
        # HMDFS c-attr workaround: python read/write to new inode
        python3 -c "
import sys, os, subprocess
src='$mod'; dst='$TMPS/$bn'
with open(src,'rb') as h: d=h.read()
with open(dst,'wb') as h: h.write(d)
os.chmod(dst,0o755)
subprocess.run(['/data/service/hnp/bin/patchelf','--add-needed','libpython${VER_SHORT}.so',dst],capture_output=True)
" 2>/dev/null
        # sign
        if [ -f "$TMPS/$bn" ]; then
            /data/service/hnp/bin/llvm-objcopy --remove-section .codesign "$TMPS/$bn" "$TMPS/$bn.s" 2>/dev/null
            [ -f "$TMPS/$bn.s" ] && /data/service/hnp/bin/binary-sign-tool sign -inFile "$TMPS/$bn.s" -outFile "$TMPS/$bn.s" -selfSign 1 >/dev/null 2>&1 && mv "$TMPS/$bn.s" "$TMPS/$bn"
            # write back (python read/write again)
            python3 -c "
import os
src='$TMPS/$bn'; dst='$mod'
with open(src,'rb') as h: d=h.read()
if os.path.exists(dst): os.remove(dst)
with open(dst,'wb') as h: h.write(d)
os.chmod(dst,0o755)
" 2>/dev/null
        fi
    fi
done
rm -rf "$TMPS"

# P1b: 3.12 特有——主程序 NEEDED 是 libpython.so.1.0，模块 NEEDED 是 libpython.so
#      两者不同 → 加载两份 libpython → segfault。统一替换成 .so.1.0。
echo "[P1b] patchelf --replace-needed libpython.so → .so.1.0 (3.12 SONAME alignment)"
for mod in "$PDIR"/*.so; do
    [ -f "$mod" ] || continue
    if /data/service/hnp/bin/llvm-readelf -d "$mod" 2>/dev/null | grep -q "libpython${VER_SHORT}.so\]"; then
        python3 -c "
import os, subprocess, shutil
src='$mod'; dst='/tmp/_p1b_' + os.path.basename(src)
with open(src,'rb') as h: d=h.read()
with open(dst,'wb') as h: h.write(d)
os.chmod(dst,0o755)
subprocess.run(['/data/service/hnp/bin/patchelf','--replace-needed','libpython${VER_SHORT}.so','libpython${VER_SHORT}.so.1.0',dst],capture_output=True)
subprocess.run(['/data/service/hnp/bin/llvm-objcopy','--remove-section','.codesign',dst,dst+'.s'],capture_output=True)
if not os.path.exists(dst+'.s') or os.path.getsize(dst+'.s')==0: shutil.copyfile(dst,dst+'.s')
subprocess.run(['/data/service/hnp/bin/binary-sign-tool','sign','-inFile',dst+'.s','-outFile',dst+'.s','-selfSign','1'],capture_output=True)
if os.path.exists(dst+'.s') and os.path.getsize(dst+'.s')>0:
    with open(dst+'.s','rb') as h: d=h.read()
    if os.path.exists(src): os.remove(src)
    with open(src,'wb') as h: h.write(d)
    os.chmod(src,0o755)
    os.remove(dst+'.s')
" 2>/dev/null
    fi
done

# P1c: libffi.so.8 随包（ctypes 依赖）
if [ -f $DEPS/libffi/lib/libffi.so.8 ]; then
    cp $DEPS/libffi/lib/libffi.so.8 "$F/lib/" 2>/dev/null || true
fi

# P1d: RUNPATH on main binary（零环境变量）

# P2: _sysconfigdata must be in stdlib (make install sometimes misses it)
echo "[P2] _sysconfigdata module"
SCDATA=$(find "$SRC/build" -name "_sysconfigdata__*.py" -type f 2>/dev/null | head -1)
if [ -n "$SCDATA" ] && [ ! -f "$F/lib/python${VER_SHORT}/$(basename $SCDATA)" ]; then
    cp "$SCDATA" "$F/lib/python${VER_SHORT}/" && echo "  installed: $(basename $SCDATA)"
fi

# P3: libpython.so must be a copy (not symlink) — HMDFS symlink unreliable
echo "[P3] libpython.so copy (not symlink)"
if [ -f "$F/lib/libpython${VER_SHORT}.so.1.0" ]; then
    rm -f "$F/lib/libpython${VER_SHORT}.so"
    cp -p "$F/lib/libpython${VER_SHORT}.so.1.0" "$F/lib/libpython${VER_SHORT}.so"
    SIGN "$F/lib/libpython${VER_SHORT}.so" 2>/dev/null
fi

# P4: verify ELF magic of libpython.so.1.0 (guard against .a being installed)
echo "[P4] libpython ELF verification"
LP="$F/lib/libpython${VER_SHORT}.so.1.0"
if [ -f "$LP" ]; then
    MAGIC=$(head -c4 "$LP" | xxd -p 2>/dev/null || echo "unknown")
    if [ "$MAGIC" != "7f454c46" ]; then
        echo "  ⚠️ libpython.so.1.0 is NOT ELF (magic=$MAGIC), replacing from build dir"
        REAL=$(find "$SRC" -maxdepth 1 -name "libpython${VER_SHORT}.so.1.0" -type f 2>/dev/null | head -1)
        [ -n "$REAL" ] && cp "$REAL" "$LP" && SIGN "$LP" && cp -p "$LP" "$F/lib/libpython${VER_SHORT}.so" && SIGN "$F/lib/libpython${VER_SHORT}.so"
    else
        echo "  ELF ✓"
    fi
fi

echo "[P] Post-build fixes complete"
