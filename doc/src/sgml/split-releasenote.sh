#! /bin/sh
# This script splits the release notes file (release-NN.sgml) for review, so
# that the translation work can be shared out in smaller pieces.
# release-NN.sgml remains untouched.
#
# Every release in release-NN.sgml (i.e. every <sect1>) gets its own set of
# files release-NN.M.K.sgml, where M is the minor version (M=0 for the major
# release NN.0, M=1 for NN.1, ...) and K is the number of the piece:
#
#   release-NN.M.0.sgml        The skeleton of the release. Each piece below is
#                              replaced by a reference such as &release-NN.M.1;.
#                              If the release is not split, this file simply
#                              contains the whole release.
#   release-NN.M.[1-].sgml     The pieces.
#
# Because the files of a release depend only on that release, adding NN.1,
# NN.2, ... on top of release-NN.sgml never changes the files of the releases
# already split.
#
#   NN.0 (<sect1 id="release-NN">)
#       Split at the markers "<!-- split-release-NN-1-start -->" and
#       "<!-- split-release-NN-1-end -->" (likewise for 2, 3, ...) in
#       release-NN.sgml, which enclose the regions to be output as the pieces.
#       If release-NN.sgml has no such markers, this script inserts them into
#       release-NN.sgml (this is done only once, and only these comment lines
#       are added): the boundaries of <sect2>, <sect3> and <sect4> are chosen
#       so that each piece contains only whole elements and the pieces have about
#       the same number of lines; the number of pieces is at most nparts (it may
#       be smaller because a piece never crosses the end of its parent element).
#       The markers can be moved by hand afterwards, then they are kept as they
#       are.
#
#   NN.M (<sect1 id="release-NN-M">, M >= 1)
#       Split automatically, no markers needed. The <listitem>s of the "Changes"
#       list are divided into pieces of about the same number of lines; the
#       number of pieces depends on the length of the list (see lines_per_part
#       and max_minor_parts below).
#
# Lines of release-NN.sgml outside of the <sect1>s are not output.
# Finally the script checks that every generated file contains only whole
# <sectN>, <itemizedlist> and <listitem> elements, and warns if not.
#
# Usage: ./split-releasenote.sh [release-NN.sgml]
#   If no argument is given, the release-NN.sgml with the largest NN in the
#   current directory is used. Run this script in doc/src/sgml.

# major release (NN.0) の分割数（最大）。release-NN.sgmlにマーカーが無いときに、
# この数以下になるようにマーカーを自動で挿入する。
# マーカーが既にある場合はマーカーの数が優先され、この値は使われない。
nparts=6

# minor release (NN.M) の分割数は、Changesの行数に応じて決める。
#   分割数 = ceil(行数 / lines_per_part)  ただし max_minor_parts を上限とする
# lines_per_part=200, max_minor_parts=10 の場合:
#   200行以下: 分割しない / 400行まで: 2分割 / 600行まで: 3分割 /
#   800行まで: 4分割 / ... / 1800行まで: 9分割 / 1801行以上: 10分割
lines_per_part=200
max_minor_parts=10

if [ $# -ge 1 ]; then
    src=$1
else
    src=`ls release-[0-9]*.sgml 2>/dev/null | grep -v '^release-[0-9]*\.[0-9]*\.[0-9]*\.sgml$' | sort -t- -k2 -n | tail -1`
fi

if [ -z "$src" ] || [ ! -f "$src" ]; then
    echo "split-releasenote.sh: release notes file not found: ${src:-release-NN.sgml}" >&2
    exit 1
fi

base=`basename "$src" .sgml`	# e.g. release-19

# The markers for the major release (NN.0)
startpat="^<!-- split-$base-[0-9]*-start -->\$"
nmark=`grep -c "$startpat" "$src"`
if [ "$nmark" -eq 0 ]; then
    # No markers: insert them (the file is rewritten only if they were inserted)
    tmp="$src.split.tmp"
    awk -v base="$base" -v nparts="$nparts" '
    function addunit(n) {
        nu++; ustart[nu] = ol[n]; uend[nu] = cl[n]
        usz[nu] = cl[n] - ol[n] + 1; upar[nu] = pr[n]
    }
    # Replace a big element by its children (its own lines stay in the skeleton)
    function expand(n, T,    i) {
        if (cl[n] - ol[n] + 1 > T && nch[n] > 0) {
            for (i = 1; i <= nch[n]; i++) expand(ch[n, i], T)
        } else addunit(n)
    }
    # Group the units into pieces; a piece never crosses the end of its parent.
    function group(T,    i, u, acc) {
        nu = 0
        for (i = 1; i <= nch[0]; i++) expand(ch[0, i], T)
        ng = 0; acc = 0
        for (u = 1; u <= nu; u++) {
            if (u == 1 || upar[u] != upar[u - 1] || acc + usz[u] > T) {
                ng++; gfirst[ng] = u; acc = 0
            }
            acc += usz[u]; glast[ng] = u
        }
    }
    { L[NR] = $0 }
    END {
        s1 = 0; e1 = 0
        for (i = 1; i <= NR; i++) {
            if (!s1 && L[i] ~ ("^[ \t]*<sect1[ \t]+id=\"" base "\"")) s1 = i
            if (s1 && L[i] ~ /^[ \t]*<\/sect1>/) { e1 = i; break }
        }
        if (s1) {
            ol[0] = s1; cl[0] = e1; sp = 0; stack[0] = 0; inc = 0; nn = 0
            for (i = s1 + 1; i < e1; i++) {
                if (inc) { if (L[i] ~ /-->/) inc = 0; continue }
                if (L[i] ~ /^[ \t]*<sect[2-5][ >]/) {
                    nn++; ol[nn] = i; pr[nn] = stack[sp]
                    ch[stack[sp], ++nch[stack[sp]]] = nn
                    stack[++sp] = nn
                } else if (L[i] ~ /^[ \t]*<\/sect[2-5]>/) {
                    cl[stack[sp]] = i; sp--
                } else if (L[i] ~ /<!--/ && L[i] !~ /-->/) inc = 1
            }
            total = e1 - s1 + 1
            step = int(total / 100); if (step < 1) step = 1
            for (T = int(total / nparts) + 1; T <= total + step; T += step) {
                group(T)
                if (ng <= nparts) break
            }
            for (g = 1; g <= ng; g++) {
                startat[ustart[gfirst[g]]] = g
                endat[uend[glast[g]]] = g
            }
        }
        for (i = 1; i <= NR; i++) {
            if (i in startat) print "<!-- split-" base "-" startat[i] "-start -->"
            print L[i]
            if (i in endat) print "<!-- split-" base "-" endat[i] "-end -->"
        }
        printf "%d\n", ng > "/dev/stderr"
    }
    ' "$src" > "$tmp" 2> "$tmp.n"
    n=`cat "$tmp.n"`
    rm -f "$tmp.n"
    if [ "${n:-0}" -gt 0 ]; then
        mv "$tmp" "$src"
        echo "split-releasenote.sh: inserted $n pairs of split markers into $src" >&2
    else
        rm -f "$tmp"
    fi
    nmark=`grep -c "$startpat" "$src"`
fi

# Check that the markers are complete before generating anything.
missing=0
i=1
while [ $i -le $nmark ]; do
    for m in $i-start $i-end; do
        if ! grep -q "^<!-- split-$base-$m -->\$" "$src"; then
            echo "split-releasenote.sh: marker '<!-- split-$base-$m -->' not found in $src" >&2
            missing=1
        fi
    done
    i=`expr $i + 1`
done
[ $missing -eq 0 ] || exit 1

comment="
<!-- 警告：このファイルは直接編集しないでください！
1. $base.sgmlを編集したら、split-releasenote.shを起動します。
2. すると各リリースごとに$base.M.K.sgml（Mはマイナーバージョン、Kは0が骨組み、1以降が分割したファイル）が生成されます。
3. $base.sgmlとともに、生成されたファイルのうち変更されたものをcommit/pushしてpull requestを作成してください。
4. レビューは生成されたファイルに対して行います。
5. 指摘された点があれば$base.sgmlに反映し、1に戻ります。
6. $base.sgmlの変更がなければ、pull requestをマージして終了です。お疲れ様でした！
-->
"

HDR=`echo "$comment"|sed -e '/^$/d'` \
awk -v base="$base" -v nparts="$nmark" -v lpp="$lines_per_part" -v maxm="$max_minor_parts" '
function openout(name) {
    out = name ".sgml"
    print ENVIRON["HDR"] > out
}

# Output the buffered major release (buf[1..nb]), split at the markers.
function flushmajor(    i, s, k) {
    s = base ".0"
    skel = s ".0.sgml"
    print ENVIRON["HDR"] > skel
    inpart = 0
    for (i = 1; i <= nb; i++) {
        if (inpart) {
            print buf[i] > out
            if (buf[i] in endm) { close(out); inpart = 0 }
        } else if (buf[i] in startm) {
            k = s "." startm[buf[i]]
            openout(k)
            print buf[i] > out
            print "&" k ";" > skel
            inpart = 1
        } else {
            print buf[i] > skel
        }
    }
    close(skel)
}

# Output the buffered minor release NN.M (buf[1..nb]), id is s, version is m.
function flushminor(s, m,    i, d, ichg, ib, ie, ni, np, total, c, prev, n, k, last, name) {
    skel = base "." m ".0.sgml"
    print ENVIRON["HDR"] > skel
    ichg = 0; ib = 0; ie = 0; ni = 0
    for (i = 1; i <= nb; i++)            # <sect2 id="release-NN-M-changes">
        if (buf[i] ~ ("<sect2[ \t]+id=\"" s "-changes\"")) { ichg = i; break }
    if (ichg) {                          # its <itemizedlist> ... </itemizedlist>
        d = 0
        for (i = ichg + 1; i <= nb; i++) {
            if (buf[i] ~ /<itemizedlist/) { if (d == 0) ib = i; d++ }
            if (buf[i] ~ /<\/itemizedlist>/) { d--; if (d == 0) { ie = i; break } }
        }
    }
    if (ib && ie) {                      # top-level <listitem>s of that list
        d = 0
        for (i = ib + 1; i < ie; i++) {
            if (buf[i] ~ /^[ \t]*<listitem[ >]/) { if (d == 0) st[++ni] = i; d++ }
            if (buf[i] ~ /<\/listitem>/) d--
        }
    }
    np = 0
    if (ni > 0) {
        total = ie - st[1]               # number of lines of the list items
        np = int((total + lpp - 1) / lpp)    # ceil(total / lpp)
        if (np > maxm) np = maxm
        if (np > ni) np = ni
    }
    if (np <= 1) {                       # no list or a short list: do not split
        for (i = 1; i <= nb; i++) print buf[i] > skel
        close(skel)
        return
    }
    n = 0; prev = 0
    for (i = 1; i <= ni; i++) {          # which piece does each item belong to
        c = int((st[i] - st[1]) * np / total) + 1
        if (c != prev) { cs[++n] = st[i]; prev = c }
    }
    for (i = 1; i < st[1]; i++) print buf[i] > skel
    for (k = 1; k <= n; k++) {
        name = base "." m "." k
        openout(name)
        last = (k < n) ? cs[k + 1] - 1 : ie - 1
        for (i = cs[k]; i <= last; i++) print buf[i] > out
        close(out)
        print "&" name ";" > skel
    }
    for (i = ie; i <= nb; i++) print buf[i] > skel
    close(skel)
}

BEGIN {
    for (i = 1; i <= nparts; i++) {
        startm["<!-- split-" base "-" i "-start -->"] = i
        endm["<!-- split-" base "-" i "-end -->"] = i
    }
    sect1re = "^[ \t]*<sect1[ \t]+id=\""
}
{
    if (insect1) {
        buf[++nb] = $0
        if ($0 ~ /^[ \t]*<\/sect1>/) {
            if (id == base) flushmajor()
            else flushminor(id, substr(id, length(base) + 2))
            insect1 = 0
        }
        next
    }
    if ($0 ~ sect1re) {
        id = $0
        sub(/^.*id="/, "", id); sub(/".*$/, "", id)
        nb = 0
        buf[++nb] = $0
        insect1 = 1
        next
    }
    # outside of <sect1>: only blank lines and one-line comments are expected
    if ($0 !~ /^[ \t]*$/ && $0 !~ /^[ \t]*<!--.*-->[ \t]*$/)
        print "split-releasenote.sh: WARNING: line " NR " is outside of <sect1> and is not output: " $0 > "/dev/stderr"
}
' "$src"

# Each generated file must contain only whole elements.
status=0
for f in "$base".[0-9]*.[0-9]*.sgml; do
    [ -f "$f" ] || continue
    for n in sect1 sect2 sect3 sect4 sect5 itemizedlist listitem; do
        o=`grep -c "^[ 	]*<$n[ >]" "$f"`
        c=`grep -c "</$n>" "$f"`
        if [ "$o" != "$c" ]; then
            echo "split-releasenote.sh: WARNING: $f: <$n> opened $o time(s) but closed $c time(s); the file is not split at element boundaries" >&2
            status=1
        fi
    done
done
exit $status
