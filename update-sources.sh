#!/bin/sh -eu
# Обновить исходники pgraft из апстрима (github.com/pgElephant/pgraft).
#
#  1) берёт тег апстрима: указанный (-r ТЕГ) или самый новый v* из
#     git ls-remote; версия пакета = тег без «v» (v1.0.0 -> 1.0.0);
#     если тег v<версия> уже есть здесь: ничего не меняет;
#  2) в ветке upstream заменяет каталог pgraft/ чистым деревом этого
#     тега и ставит тег v<версия> (на него ссылается .gear/rules: tar
#     архива исходников), в main вливает upstream и сохраняет теги
#     (gear-store-tags);
#  2а) в main заново кладёт зависимости Go в pgraft/src/vendor (go mod
#     vendor, системный golang): сборка в hasher идёт без сети;
#  3) ставит в spec Version, Release: alt1 и запись в changelog;
#  4) с ключом -c: gear-commit и сборка всех вариантов из .gear/variants с
#     выкладкой (~/claude-desktop/git/RPM/build-gear.sh pgraft).
# Наши правки апстрима (они попадают в патч, правило diff в .gear/rules)
# остаются в main; при конфликте слияния скрипт останавливается, тогда
# разрешить конфликт руками и продолжить с шага 3 (см. README.md).
#
# Запуск: ./update-sources.sh [-c] [-r ТЕГ]
NAME=pgraft
URL=https://github.com/pgElephant/pgraft.git
DIR=pgraft

COMMIT=0
REF=""
while getopts cr: o; do
	case "$o" in
		c) COMMIT=1 ;;
		r) REF="$OPTARG" ;;
		*) echo "usage: $0 [-c] [-r TAG]" >&2; exit 2 ;;
	esac
done

G="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SPEC="$G/$NAME.spec"
cd "$G"
[ -z "$(git status --porcelain)" ] || { echo "uncommitted changes in $G, commit them first" >&2; exit 1; }
[ "$(git branch --show-current)" = main ] || { echo "switch to branch main first" >&2; exit 1; }

# тег апстрима
if [ -z "$REF" ]; then
	REF="$(git ls-remote --tags --refs "$URL" 'v*' | sed 's|.*refs/tags/||' | sort -V | tail -1)"
	[ -n "$REF" ] || { echo "no v* tags in $URL" >&2; exit 1; }
fi
VER="${REF#v}"
OLD="$(sed -n 's/^Version:[[:space:]]*//p' "$SPEC")"
echo "upstream: $REF, spec: $OLD"
if git rev-parse -q --verify "refs/tags/v$VER" >/dev/null; then
	echo "already up to date (tag v$VER exists)"
	exit 0
fi

T="$(mktemp -d "${TMPDIR:-/tmp}/$NAME-src.XXXXXX")"
trap 'rm -rf "$T"' EXIT
git clone -q --depth 1 --branch "$REF" "$URL" "$T/src"
rm -rf "$T/src/.git"

# ветка upstream: чистое дерево апстрима
git switch -q upstream
git rm -rq "$DIR"
mkdir "$DIR"
cp -a "$T/src/." "$DIR/"
git add -A "$DIR"
git commit -qm "$DIR $REF (upstream)"
git tag "v$VER"

# main: влить апстрим, сохранить теги для gear
git switch -q main
git merge -q --no-edit -m "Merge upstream $REF" upstream

# зависимости Go для сборки без сети (в hasher): src/vendor
(cd "$DIR/src" && rm -rf vendor && GOTOOLCHAIN=local GOFLAGS=-mod=mod go mod tidy && GOTOOLCHAIN=local go mod vendor)
git add -A "$DIR/src"
git commit -qm "$DIR/src/vendor for $REF" || :

# spec
sed -i "s/^\(Version:[[:space:]]*\).*/\1$VER/; s/^\(Release:[[:space:]]*\).*/\1alt1/" "$SPEC"
# changelog и теги апстрима вручную: add_changelog и gear-store-tags не
# разбирают spec с @pgver@ (specsubst)
PACKAGER="$(sed -n 's/^Packager:[[:space:]]*//p' "$SPEC")"
sed -i "/^%changelog/a * $(LC_ALL=C date '+%a %b %d %Y') $PACKAGER $VER-alt1\\n- $REF\\n" "$SPEC"
echo "$(git rev-parse "v$VER") v$VER" >> .gear/tags/list
git add -A
echo "updated to $VER"

if [ "$COMMIT" = 1 ]; then
	gear-commit --no-edit
	"$G/../build-gear.sh" "$(basename "$G")"
else
	echo "next: check the spec, then gear-commit && ../build-gear.sh $(basename "$G")"
fi
