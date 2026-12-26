#!/usr/bin/env bash
# Differential tests: ./wc vs GNU wc.
# usage: ./test_wc.sh [-n] [-v] [-s] [group...]
set -u

usage() {
    cat <<USAGE
usage: $0 [-n] [-v] [-s] [group...]
  -n  dry run: list the commands, run nothing
  -v  show expected/actual output on failure
  -s  strict: stderr text must match too
groups: counts flags files stdin locale big parse reject info quirks
env: BIN=./wc  REF=/usr/bin/wc  NO_COLOR=1  FORCE_COLOR=1
USAGE
}

DRY=0 VERBOSE=0 STRICT=0
while getopts nvsh o; do
    case $o in
        n) DRY=1 ;; v) VERBOSE=1 ;; s) STRICT=1 ;;
        h) usage; exit 0 ;; *) usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
ONLY=" $* "

BIN=$(realpath "${BIN:-./wc}") REF=${REF:-$(type -P wc)}
[[ $DRY == 1 || -x $BIN ]] || { echo "not executable: $BIN" >&2; exit 2; }

FX=tests   # test files, kept between runs
T=$(mktemp -d) || exit 2   # captured output only
trap 'rm -rf -- "$T"; [[ -f noperm ]] && chmod 644 noperm' EXIT
mkdir "$T/out"
export LC_ALL=C.UTF-8 ASAN_OPTIONS=exitcode=99
unset POSIXLY_CORRECT

# ---------- fixtures ----------
# (re)written on every run, so they're always in a known state
make_fixtures() {
: > empty
printf 'hello world\nfoo bar baz\n' > a
printf 'one\ntwo\nthree\n' > b
printf 'no newline' > nonl
printf '\n\n\n' > blank
printf ' \t\v\f\r \n' > space
printf '  lead   and   trail   \n' > gaps
printf 'a\tb\n12345678\tx\n' > tabs
printf 'longest line has no newline\nx\nthis one is even longer than that' > longlast
printf 'abcdef\rxy\nab\fcdefgh\n' > crff
printf 'h\xc3\xa9llo w\xc3\xb6rld\n' > utf8
printf '\xe6\x97\xa5\xe6\x9c\xac \xf0\x9f\x98\x80\n' > wide
printf 'e\xcc\x81\n' > combining
printf 'ab\0cd ef\0\n' > nul
printf 'ok \xff\xfe bad \xc3\n' > badutf
printf 'a\xc2\xa0b\n' > nbsp
printf '\x01\x02 \x7f\n' > ctrl
cp a 'with space'; cp a ./-l; cp a ./--help
cp a $'new\nline'
mkdir -p dir
cp a noperm
head -c 300000 /dev/zero | tr '\0' x > longline
yes 'lorem ipsum dolor sit amet' | head -n 200000 > big
# 2-byte chars at odd offsets: splits one across any even-sized read buffer
{ printf x; yes $'\xc3\xa9' | head -n 100000 | tr -d '\n'; echo; } > split
}

if ((!DRY)); then
    mkdir -p "$FX" && cd "$FX" || exit 2
    make_fixtures
fi

# ---------- look ----------
if [[ -z ${NO_COLOR-} && ( -t 1 || -n ${FORCE_COLOR-} ) ]]; then
    R=$'\e[31m' G=$'\e[32m' Y=$'\e[33m' C=$'\e[36m'
    B=$'\e[1m' D=$'\e[2m' X=$'\e[0m'
else
    R= G= Y= C= B= D= X=
fi
RULE='────────────────────────────────────────────────────────────'

# ---------- harness ----------
pass=0 fail=0 skip=0 group= active=1
gpass=0 gfail=0
failed=()

tally() { # close the previous group
    ((DRY || gpass + gfail == 0)) && return
    local col=$G; ((gfail)) && col=$R
    printf '  %s%d/%d passed%s\n' "$col" "$gpass" $((gpass + gfail)) "$X"
    gpass=0 gfail=0
}

section() {
    tally
    group=$1
    [[ $ONLY == "  " || $ONLY == *" $group "* ]] && active=1 || active=0
    ((active)) || return 0
    local line="── $group $RULE"
    printf '\n%s%s%s%s\n' "$B" "$C" "${line:0:60}" "$X"
}

# run <binary> <tag> <command>
run() {
    W=$1 timeout 10 bash -c 'wc() { "$W" "$@"; }; '"$3" \
        >"$T/out/$2.o" 2>"$T/out/$2.e"
    echo $? >"$T/out/$2.s"
}

# one captured stream, with invisible characters made visible
show() { # <label> <color> <file>
    if [[ ! -s $3 ]]; then
        printf '        %s%-4s%s %s(empty)%s\n' "$2" "$1" "$X" "$D" "$X"
        return
    fi
    local line label=$1
    while IFS= read -r line || [[ -n $line ]]; do
        printf '        %s%-4s%s %s\n' "$2" "$label" "$X" "$line"
        label=
    done < <(head -c 300 "$3" | cat -vET | sed 's/ /·/g')
}

ok() {
    ((pass++, gpass++))
    printf '  %s✓%s %s\n' "$G" "$X" "$1"
}

bad() {
    ((fail++, gfail++))
    failed+=("$group"$'\t'"$1"$'\t'"$2")
    printf '  %s✗ %s%s\n      %s↳ %s%s\n' "$R$B" "$1" "$X" "$Y" "$2" "$X"
    ((VERBOSE)) || return 0
    local k name
    for k in o e; do
        name=stdout; [[ $k == e ]] && name=stderr
        [[ -s $T/out/got.$k || -s $T/out/exp.$k ]] || continue
        cmp -s "$T/out/exp.$k" "$T/out/got.$k" && continue
        printf '      %s%s%s\n' "$D" "$name" "$X"
        [[ -e $T/out/exp.$k ]] && show want "$G" "$T/out/exp.$k"
        show got "$R" "$T/out/got.$k"
    done
}

begin() { # common filtering; returns 1 if the case shouldn't run
    ((active)) || return 1
    ((DRY)) && { printf '  %s$%s %s\n' "$D" "$X" "$1"; return 1; }
    rm -f "$T"/out/*
}

# same behaviour as GNU wc
t() {
    begin "$1" || return 0
    run "$REF" exp "$1"; run "$BIN" got "$1"
    local why=
    cmp -s "$T/out/exp.s" "$T/out/got.s" ||
        why="exit $(<"$T/out/got.s"), want $(<"$T/out/exp.s")"
    cmp -s "$T/out/exp.o" "$T/out/got.o" || why+="${why:+; }stdout"
    if ((STRICT)); then
        local x
        for x in exp got; do
            sed -E "s#($REF|$BIN)#wc#g" "$T/out/$x.e" >"$T/out/$x.n"
        done
        cmp -s "$T/out/exp.n" "$T/out/got.n" || why+="${why:+; }stderr"
    else
        local e=0 g=0
        [[ -s $T/out/exp.e ]] && e=1
        [[ -s $T/out/got.e ]] && g=1
        ((e == g)) || why+="${why:+; }stderr presence"
    fi
    [[ -z $why ]] && ok "$1" || bad "$1" "$why"
}

# must be refused: exit 1, silent stdout, message on stderr
rej() {
    begin "$1" || return 0
    run "$BIN" got "$1"
    local s; s=$(<"$T/out/got.s")
    if [[ $s == 1 && ! -s $T/out/got.o && -s $T/out/got.e ]]; then ok "$1"
    else bad "$1" "want exit 1 + stderr only, got exit $s"; fi
}

# must succeed and print something (--help / --version text is yours)
info() {
    begin "$1" || return 0
    run "$BIN" got "$1"
    local s; s=$(<"$T/out/got.s")
    if [[ $s == 0 && -s $T/out/got.o && ! -s $T/out/got.e ]]; then ok "$1"
    else bad "$1" "want exit 0 + stdout only, got exit $s"; fi
}

if ((!DRY)); then
    mode=normal; ((STRICT)) && mode=strict
    printf '%swc test suite%s\n' "$B" "$X"
    printf '  %sref %s %s\n' "$D" "$X" "$("$REF" --version | head -n1)"
    printf '  %sbin %s %s\n' "$D" "$X" "$BIN"
    printf '  %smode%s %s\n' "$D" "$X" "$mode"
fi

# ---------- cases ----------
section counts
for f in empty a b nonl blank space gaps tabs longlast crff nul; do
    t "wc $f"
    t "wc -L $f"
    t "wc -lwmcL $f"
done

section flags
for o in -l -w -c -m -L --lines --words --bytes --chars --max-line-length; do
    t "wc $o a"
done
for o in -lw -wl -cm -mc -Lc -lwc -cwl -Lmwcl; do t "wc $o a utf8"; done
t "wc -l -w -c a"
t "wc -c -w -l a"
t "wc -lll a"
t "wc -l --lines a"
t "wc --words -l --bytes a"

section files
t "wc a b"
t "wc a a a"
t "wc -l a b"
t "wc -L a b longlast"
t "wc a empty"
t "wc empty empty"
t "wc big a"
t "wc -c big a"
t "wc 'with space'"
t "wc missing"
t "wc a missing b"
t "wc missing1 missing2"
t "wc -l a missing"
t "wc dir"
t "wc a dir b"
t "wc ''"
if [[ $EUID -ne 0 ]]; then
    # unreadable only while testing, so git and cp don't choke on it later
    ((DRY)) || chmod 000 noperm
    t "wc noperm"; t "wc a noperm b"
    ((DRY)) || chmod 644 noperm
else
    ((skip += 2))
    ((active && !DRY)) &&
        printf '  %s○ 2 permission tests skipped (running as root)%s\n' "$Y" "$X"
fi
t "wc /dev/null"
t "wc /proc/version"
t "wc -c /proc/version"
t "wc a > /dev/full"

section stdin
t "wc < a"
t "wc -l < a"
t "wc -c < big"
t "cat a | wc"
t "cat a | wc -c"
t "printf '' | wc"
t "wc - < a"
t "cat a | wc - b"
t "cat a | wc b -"
t "cat a | wc - -"
t "wc -l /dev/stdin < a"
t "{ printf 'hel'; sleep 0.1; printf 'lo\n'; } | wc"
t "{ printf 'h\xc3'; sleep 0.1; printf '\xa9\n'; } | wc -mwL"
# stdin already partly consumed: -c must count what's LEFT
t "{ head -c 5 >/dev/null; wc -c; } < big"
t "{ head -c 5 >/dev/null; wc; } < a"
t "wc <&-"

section locale
for f in utf8 wide combining; do
    t "wc -lwmcL $f"
    t "LC_ALL=C wc -lwmcL $f"
done
t "wc -m utf8 wide"

section big
t "wc big"
t "wc -l big"
t "wc longline"
t "wc -L longline"
t "wc split"
t "wc -m split"
t "cat split | wc -mwL"
t "head -c 10000000 /dev/zero | wc"

section parse
t "wc a -l"
t "wc a -l b -w"
t "wc -- a"
t "wc -l -- a b"
t "wc -- -l"
t "wc -l -- --help"
t "wc ./-l"
t "wc -- a -w"
t "wc -- --"
t "wc - -- < a"
t "POSIXLY_CORRECT=1 wc a -l"

section reject
for o in -z -x -1 -h -v -lz -zl '-l -q' '-c=1' '-l5' \
    --nope --linez --linesx --LINES --lines=1 --bytes= --help=me \
    --version=2 --=x ---lines; do
    rej "wc $o a"
done
rej "wc a -z"
rej "wc -z missing"
rej "wc -z --help"
rej "wc -z --version"
# real GNU options you haven't implemented
rej "wc --total=always a"
rej "wc --files0-from=a"

section info
info "wc --help"
info "wc --version"
info "wc --help missing"
info "wc --version missing"
info "wc -l --help a"
info "wc a --help"
info "wc --help -z"
info "wc --version --nope"
t "wc --help > /dev/full"
t "wc --version > /dev/full"

section quirks
# GNU extras: long-option abbreviations, odd bytes, odd names
for o in --b --c --li --max --w; do t "wc $o a"; done
info "wc --h"
info "wc --vers"
for f in badutf nbsp ctrl; do
    t "wc -lwmcL $f"
    t "LC_ALL=C wc -lwmcL $f"
done
t "POSIXLY_CORRECT=1 wc -w nbsp"
t "wc \$'new\nline'"

tally
((DRY)) && exit 0

printf '\n%s%s%s\n' "$D" "$RULE" "$X"
if ((fail)); then
    printf '%sFailed cases%s\n' "$B" "$X"
    for row in "${failed[@]}"; do
        IFS=$'\t' read -r g cmd why <<<"$row"
        printf '  %s%-7s%s %s  %s(%s)%s\n' "$C" "$g" "$X" "$cmd" "$D" "$why" "$X"
    done
    echo
fi
printf '%s%d passed%s  ' "$G$B" "$pass" "$X"
col=$D; ((fail)) && col=$R$B
printf '%s%d failed%s  ' "$col" "$fail" "$X"
printf '%s%d skipped%s  %sin %ds%s\n' "$Y" "$skip" "$X" "$D" "$SECONDS" "$X"
((fail == 0))