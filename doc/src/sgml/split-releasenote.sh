#! /bin/sh
# This script splits the release notes file (release-NN.sgml) into
# (nparts + 1) files: namely release-NN-[0-nparts].sgml.
# release-NN.sgml remains untouched. release-NN-0.sgml is the skeleton in which
# the other parts are referenced as &release-NN-1; etc.
#
# Usage: ./split-releasenote.sh [release-NN.sgml]
#   If no argument is given, the release-NN.sgml with the largest NN in the
#   current directory is used. Run this script in doc/src/sgml.
#
# "<!-- split-release-NN-1-start --> and <!-- split-release-NN-1-end --> etc.
# (1 to nparts) and "<!-- split-release-NN-0-end -->" must be in
# release-NN.sgml in order to get this script working.

# 分割数（release-NN-0.sgmlを除いた、本文を収めるファイルの数）。
# 変更したら、release-NN.sgml側のマーカーも同じ数だけ用意すること。
nparts=4

if [ $# -ge 1 ]; then
    src=$1
else
    src=`ls release-[0-9]*.sgml 2>/dev/null | sort -t- -k2 -n | tail -1`
fi

if [ -z "$src" ] || [ ! -f "$src" ]; then
    echo "split-releasenote.sh: release notes file not found: ${src:-release-NN.sgml}" >&2
    exit 1
fi

base=`basename "$src" .sgml`	# e.g. release-19

# Check that all markers exist before generating anything.
missing=0
markers="0-end"
i=1
while [ $i -le $nparts ]; do
    markers="$markers $i-start $i-end"
    i=`expr $i + 1`
done
for m in $markers; do
    if ! grep -q "^<!-- split-$base-$m -->\$" "$src"; then
        echo "split-releasenote.sh: marker '<!-- split-$base-$m -->' not found in $src" >&2
        missing=1
    fi
done
[ $missing -eq 0 ] || exit 1

comment="
<!-- 警告：このファイルは直接編集しないでください！
1. $base.sgmlを編集したら、split-releasenote.shを起動します。
2. すると$base-[0-$nparts].sgmlが生成されます。
3. $base.sgmlとともに$base-[0-$nparts].sgmlのうち変更されたファイルをcommit/pushしてpull requestを作成してください。
4. レビューは$base-[0-$nparts].sgmlに対して行います。
5. 指摘された点があれば$base.sgmlに反映し、1に戻ります。
6. $base.sgmlの変更がなければ、pull requestをマージして終了です。お疲れ様でした！
-->
"

# release-NN-0.sgmlに挿入する &release-NN-1; ... &release-NN-<nparts>; の行
refs=""
i=1
while [ $i -le $nparts ]; do
    refs="$refs&$base-$i;\\
"
    i=`expr $i + 1`
done
refs=`printf '%s' "$refs" | sed -e '$s/\\\\$//'`

echo "$comment"|sed -e '/^$/d' > $base-0.sgml
sed -e "/^<!-- split-$base-1-start -->\$/,/^<!-- split-$base-$nparts-end -->\$/d" \
    -e "/<!-- split-$base-0-end -->/i\\
$refs" \
    $src >> $base-0.sgml
i=1
while [ $i -le $nparts ]; do
    echo "$comment"|sed -e '/^$/d' > $base-$i.sgml
    sed -n -e "/^<!-- split-$base-$i-start -->\$/,/^<!-- split-$base-$i-end -->\$/p" $src >> $base-$i.sgml
    i=`expr $i + 1`
done
