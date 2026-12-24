#!/usr/bin/env bash
#
# Test suite for rsyncnow.
#
# Most of the tests run rsyncnow and plain `rsync -a` with the same SRC and
# DST arguments, each in its own copy of a small directory tree, and then
# check that both have produced the same files and the same exit status.
#
# Usage: test/run.sh [-k] [GROUP|TEST...]
#
#   -k      - Keep the work directory (its path is printed at the end)
#   GROUP   - Run only the tests from that group (local, ssh, daemon, extra)
#   TEST    - Run only that test (e.g. L02)
#
# Groups:
#   local   - Local sources and destinations
#   ssh     - Remote sources and destinations, using ssh to localhost. If
#             `ssh localhost` doesn't work without a password or a prompt,
#             a stand-in for ssh is used, which runs the commands locally.
#             A temporary directory is created in $HOME for these tests.
#   daemon  - Rsync daemon sources and destinations. A daemon is started on
#             127.0.0.1 for these tests. Skipped if it can't be started.
#   extra   - Tests that don't compare rsyncnow with rsync
#
# Environment variables:
#   RSYNCNOW            - Script to test (default: ../rsyncnow)
#   RSYNCNOW_TEST_RSYNC - Rsync to test with (default: rsync)
#   RSYNCNOW_TEST_PORT  - Port for rsync daemon (default: 8873)
#   RSYNCNOW_TEST_JOBS  - Number of tests to run in parallel (default: 8)
#
# Requirements: bash, findutils, coreutils, procps (pgrep), rsync, ruby

set -u

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Runs a command, and terminates it after $1 seconds (for systems without
# the command timeout)
command -v timeout > /dev/null || timeout() {
  ruby -e '
    pid= spawn *ARGV[1..]
    Thread.new { sleep ARGV[0].to_f; Process.kill "TERM", pid }
    Process.wait pid
    exit $?.exitstatus|| 124
  ' "$@"
}
export RSYNCNOW=${RSYNCNOW:-$HERE/../rsyncnow}
export PORT=${RSYNCNOW_TEST_PORT:-8873}
export USER=${USER:-$(id -un)}
JOBS=${RSYNCNOW_TEST_JOBS:-8}

# Options for rsyncnow without -e=ssh, which is needed for rsync daemon
DX="-- -a -- -lptgoD0 --files-from=-"

#######################################################################
# Tests which compare rsyncnow with rsync. Format of a line is:
#
#   name|group|working directory|SRC... DST|rsyncnow options|rsync options
#
# The following is replaced in SRC and DST:
#
#   {R} - Absolute path of the directory tree (see function setup)
#   {P} - Path of the directory tree inside of rsync daemon's module "mod"
#   {H} - Name of the temporary directory in $HOME (contains file1, sub/file2)
#   {U} - Current user

tests() { cat <<EOF
L01|local|.|a/ b||
L02|local|.|a b||
L03|local|.|./a/ b||
L04|local|.|./a b||
L05|local|.|a// b||
L06|local|.|a/. b||
L07|local|.|a/./ b||
L08|local|.|a/sub/../ b||
L09|local|.|a/sub/.. b||
L10|local|.|{R}/a/ {R}/b||
L11|local|.|{R}/a {R}/b||
L12|local|a|. ../b||
L13|local|a|./ ../b||
L14|local|a/sub|.. ../../b||
L15|local|a/sub|../ ../../b||
L16|local|b|../a/ .||
L17|local|a2|../a/ ../b||
L18|local|a2|../a ../b||
L19|local|.|a/sub/ b||
L20|local|.|a/sub b||
L21|local|.|{R}/a/./sub/ b||
L22|local|.|{R}/a/../a2 b||
L23|local|.|a/ a b||
L24|local|.|a a2 b||
L25|local|.|a/ a2/ b||
L26|local|.|a/ a2 b||
L27|local|.|'sp ace/' b||
L28|local|.|'sp ace' b||
L29|local|.|empty/ b||
L34|local|.|empty/ nb||
L35|local|.|empty/ a2 nb||
L36|local|.|a2/ a/ b||
L30|local|.|empty b||
L31|local|.|single/ nb||
L32|local|.|single nb||
L33|local|.|nope b||
F01|local|.|a/file1 b||
F02|local|.|a/file1 b/||
F03|local|.|a/file1 b/newname||
F04|local|.|a/file1 b/sub/||
F05|local|.|{R}/a/file1 {R}/b||
F06|local|.|a/sub/file2 b||
F07|local|.|a/file1 a2/other b||
F08|local|.|a/file1 a2 b||
F09|local|.|a/* b||
F10|local|.|a/file1 nb||
F11|local|.|a/file1 nb/||
F12|local|.|a/file1 a2/other||
F13|local|.|a/file1 stale||
F14|local|.|a/file1 stale/file1||
F15|local|.|a/sub/file2 a/file1 nb||
F16|local|.|a/file1 a2/other nb/||
F17|local|.|a/file1 a/sub nb||
F18|local|.|odd/ünï b/newname||
F19|local|.|odd/ünï a/file1 b||
F20|local|.|'odd/x -> y' b||
S01|local|.|lnk/ b||
S02|local|.|lnk b||
S03|local|.|lnk/l b||
S04|local|.|lnk/dl b||
S05|local|.|lnk/dl/ b||
S06|local|.|adir/ b||
S07|local|.|adir b||
N01|local|.|odd/ b||
N02|local|.|odd b||
D01|local|.|a/ nb||
D02|local|.|a/ nb/||
D03|local|.|a/ nb/x/y||
D04|local|.|a nb||
D05|local|.|a/ b/||
D06|local|.|a/ {R}/b/||
D07|local|.|a/ a2/other||
D08|local|.|a/ stale||
D09|local|.|a stale||
D10|local|.|a/ synced||
D11|local|.|a/ synced/||
O01|local|.|a/ b|-- -aniRe=ssh --size-only -- -lptgoD0e=ssh --files-from=- -W|
O02|local|.|a b|-- -aniRe=ssh --|
O03|local|.|a/ a2 b|-s 3 -b 1 -q 2|
O04|local|.|a/ nb|-b 1|
O05|local|.|a/sub a/file1 nb|-b 1 -s 2|
O06|local|.|a/ a2/ single/ lnk/ odd/ nb|-s 4 -b 1|
O07|local|.|a a2 single lnk nb/|-s 2|
O08|local|.|a/ a2/ single/ lnk/ odd/ b|-f 1|
O13|local|.|a/ b|-- -- -lptgoD -W|
O14|local|.|a b|-- -a -- -lptgoD|
O15|local|.|a/ stale|-- -a --size-only|
O16|local|.|a/ a2 b|-v|
O17|local|.|a/ b|-- -- -lptgoD --files-from=nosuchlist|
O09|local|.|a/ a2/ single/ lnk/ odd/ nb|-f 2 -s 2|
O10|local|.|a a2 single nb|-f 1 -b 1|
O11|local|.|a/ a2 b|-f 5|
O12|local|.|a/file1 a2/other a/sub b|-f 2|
X01|local|.|a/ del|--delete|--delete
X02|local|.|a/ del/|--delete -b 1|--delete
X03|local|.|a named|--delete|--delete
X04|local|.|a a2 named|--delete|--delete
X05|local|.|odd/ delodd|--delete|--delete
X06|local|.|rep/ repdst|--delete|--delete
X07|local|.|a/ nb|--delete|--delete
X08|local|.|a/file1 del|--delete|--delete
X09|local|.|a/ del|--delete -s 3 -b 2 -q 3|--delete
X10|local|.|{R}/a/ {R}/del|--delete|--delete
X11|local|.|a/sub/ del|--delete|--delete
X12|local|.|empty/ del|--delete|--delete
X13|local|.|a/ synced|--delete|--delete
X14|local|.|a/sub a/file1 named/a|--delete -f 1|--delete
Y01|local|.|a/sub/ b|-R|-R
Y02|local|.|a/sub b|-R|-R
Y03|local|.|a b|-R|-R
Y04|local|.|./a/sub/ b|-R|-R
Y05|local|.|{R}/a/sub/ b|-R|-R
Y06|local|.|a/./sub/ b|-R|-R
Y07|local|.|{R}/a/./sub b|-R|-R
Y08|local|.|a/./ b|-R|-R
Y09|local|.|a/sub/file2 b|-R|-R
Y10|local|.|a/sub/file2 nb|-R|-R
Y11|local|.|{R}/a/./sub/file2 b/newname|-R|-R
Y12|local|.|a/file1 a2/other b|-R|-R
Y13|local|.|a/ a2 nb|-R|-R
Y14|local|.|a/sub/../ b|-R|-R
Y15|local|a|. ../b|-R|-R
Y16|local|a/sub|./ ../../b|-R|-R
Y17|local|.|'sp ace/in ner' b|-R|-R
Y18|local|.|a/* b|-R|-R
Y19|local|.|lnk/ odd nb|-R -f 1 -b 1|-R
Y20|local|.|a/sub/ a/sub/file2 a b|-R|-R
Y21|local|.|a/ named|-R --delete|-R --delete
Y22|local|.|a/sub/ named|-R --delete|-R --delete
Y23|local|.|a/./sub/ del|-R --delete|-R --delete
Y24|local|.|a a2 named|-R --delete|-R --delete
Y25|local|.|a/./sub/ a2/ del|-R --delete|-R --delete
Y26|local|.|a/./ del|-R --delete -b 2|-R --delete
Y27|local|.|odd/./ delodd|-R --delete|-R --delete
Y28|local|.|{R}/rep/./ repdst|-R --delete|-R --delete
R01|ssh|.|localhost:{R}/a/ b||
R02|ssh|.|localhost:{R}/a b||
R03|ssh|.|localhost:{R}/a/file1 b||
R04|ssh|.|localhost:{R}/a/file1 b/newname||
R05|ssh|.|{U}@localhost:{R}/a/ b||
R06|ssh|.|localhost:{R}/a/ localhost:{R}/a2/ b||
R07|ssh|.|localhost:{R}/a localhost:{R}/a2/other b||
R08|ssh|.|localhost:{R}/a/ nb||
R09|ssh|.|localhost:{R}/single/ nb||
R10|ssh|.|'localhost:{R}/a/*' b||
R11|ssh|.|'localhost:{R}/sp ace/' b||
R12|ssh|.|localhost:{R}/a/sub b||
R13|ssh|.|localhost:{R}/a/sub/../ b||
R14|ssh|.|localhost:{R}/a/. b||
R15|ssh|.|localhost:{R}/lnk/ b||
R16|ssh|.|localhost:{R}/odd/ b||
R17|ssh|.|localhost:{H}/ b||
R18|ssh|.|localhost:{H} b||
R19|ssh|.|localhost:{H}/sub b||
R20|ssh|.|localhost:{H}/file1 b||
R21|ssh|.|'localhost:~/{H}/' b||
R22|ssh|.|'localhost:~/{H}' b||
R23|ssh|.|'localhost:~/{H}/file1' b/newname||
R24|ssh|.|localhost:{R}/a localhost:{R}/lnk/ b|-s 2 -b 2|
R26|ssh|.|'localhost:{R}/a/file*' nb||
R27|ssh|.|'localhost:{R}/a/file*' stale/file1||
R28|ssh|.|'localhost:{R}/a/file*' b||
R29|ssh|.|'localhost:{R}/a/file*' nb/||
R30|ssh|.|'localhost:{R}/a/s*' nb||
R31|ssh|.|'localhost:{R}/a/*' nb|-- -a --rsh=ssh --exclude=sub|--exclude=sub
R32|ssh|.|'localhost:{R}/lnk/[fl]' nb|-- -a --rsh=ssh --exclude=l|--exclude=l
T01|ssh|.|a/ localhost:{R}/b||
T02|ssh|.|a localhost:{R}/b||
T03|ssh|.|a/ localhost:{R}/nb||
T04|ssh|.|single/ localhost:{R}/nb||
T05|ssh|.|lnk localhost:{R}/nb||
T06|ssh|.|odd/ localhost:{R}/b||
T07|ssh|.|a/file1 localhost:{R}/b||
T08|ssh|.|a/file1 localhost:{R}/b/newname||
T09|ssh|.|a/ a2 {U}@localhost:{R}/b||
T10|ssh|.|a/ localhost:{R}/nb|-b 1|
T11|ssh|.|a/ a2/ single/ lnk/ localhost:{R}/nb|-s 3 -b 1|
T12|ssh|.|a a2/ single localhost:{R}/nb|-f 1|
R25|ssh|.|localhost:{R}/a localhost:{R}/a2/ localhost:{R}/lnk b|-f 2|
X20|ssh|.|localhost:{R}/a/ del|--delete|--delete
X21|ssh|.|a/ localhost:{R}/del|--delete|--delete
X22|ssh|.|localhost:{R}/a localhost:{R}/a2 named|--delete|--delete
X23|ssh|.|odd/ localhost:{R}/delodd|--delete|--delete
X24|ssh|.|localhost:{R}/odd/ delodd|--delete -b 2|--delete
X25|ssh|.|'localhost:~/{H}/' del|--delete|--delete
X26|ssh|.|rep/ localhost:{R}/repdst|--delete|--delete
Y40|ssh|.|localhost:{R}/a/sub/ b|-R|-R
Y41|ssh|.|localhost:{R}/a/./sub b|-R|-R
Y42|ssh|.|a/sub/ localhost:{R}/b|-R|-R
Y43|ssh|.|localhost:{H}/sub b|-R|-R
Y44|ssh|.|'localhost:~/{H}/sub' b|-R|-R
Y45|ssh|.|localhost:{R}/./a/ named|-R --delete|-R --delete
Y46|ssh|.|a/./ localhost:{R}/del|-R --delete|-R --delete
Y47|ssh|.|localhost:{R}/a/./sub/file2 localhost:{R}/a2/./other nb|-R|-R
G01|daemon|.|rsync://localhost:$PORT/mod/{P}/a/ b|$DX|
G02|daemon|.|rsync://localhost:$PORT/mod/{P}/a b|$DX|
G03|daemon|.|localhost::mod/{P}/a/ b|-- -a --port=$PORT -- -lptgoD0 --port=$PORT --files-from=-|--port=$PORT
G04|daemon|.|localhost::mod/{P}/a b|-- -a --port=$PORT -- -lptgoD0 --port=$PORT --files-from=-|--port=$PORT
G05|daemon|.|rsync://localhost:$PORT/mod/{P}/a/file1 b|$DX|
G06|daemon|.|rsync://localhost:$PORT/mod/{P}/a/file1 b/newname|$DX|
G07|daemon|.|rsync://localhost:$PORT/one b|$DX|
G08|daemon|.|rsync://localhost:$PORT/one/ b|$DX|
G09|daemon|.|rsync://localhost:$PORT/mod/{P}/lnk b|$DX|
G10|daemon|.|rsync://localhost:$PORT/mod/{P}/empty rsync://localhost:$PORT/mod/{P}/odd/ b|$DX|
G11|daemon|.|rsync://localhost:$PORT/mod/{P}/single/ nb|$DX|
G12|daemon|.|rsync://localhost:$PORT/mod/{P}/a/sub/../ b|$DX|
G13|daemon|.|a/ rsync://localhost:$PORT/mod/{P}/b|$DX|
G14|daemon|.|a rsync://localhost:$PORT/mod/{P}/b|$DX|
G15|daemon|.|single/ rsync://localhost:$PORT/mod/{P}/nb|$DX|
G16|daemon|.|rsync://localhost:$PORT/mod/{P}/a rsync://localhost:$PORT/mod/{P}/a2/ rsync://localhost:$PORT/mod/{P}/single b|-f 1 $DX|
G17|daemon|.|rsync://localhost:$PORT/mod/{P}/a/file1 rsync://localhost:$PORT/mod/{P}/a2/other b|$DX|
G18|daemon|.|rsync://localhost:$PORT/mod/{P}/a/file1 rsync://localhost:$PORT/mod/{P}/a/sub nb|$DX|
G19|daemon|.|rsync://localhost:$PORT/mod/{P}/a/sub/file2 rsync://localhost:$PORT/mod/{P}/a2/other b|-R $DX|-R
Y48|ssh|.|'localhost:{R}/a/*' b|-R|-R
G20|daemon|.|'rsync://localhost:$PORT/mod/{P}/a/file*' nb|$DX|
X30|daemon|.|rsync://localhost:$PORT/mod/{P}/a/ del|--delete $DX|--delete
X31|daemon|.|a/ rsync://localhost:$PORT/mod/{P}/del|--delete $DX|--delete
X32|daemon|.|rsync://localhost:$PORT/mod/{P}/a named|--delete $DX|--delete
X33|daemon|.|rsync://localhost:$PORT/mod/{P}/odd/ delodd|--delete $DX|--delete
X34|daemon|.|rsync://localhost:$PORT/one del|--delete $DX|--delete
Y60|daemon|.|rsync://localhost:$PORT/mod/{P}/./a/sub/ b|-R $DX|-R
Y61|daemon|.|rsync://localhost:$PORT/one/sub b|-R $DX|-R
Y62|daemon|.|rsync://localhost:$PORT/one b|-R $DX|-R
Y63|daemon|.|a/sub/ rsync://localhost:$PORT/mod/{P}/b|-R $DX|-R
Y64|daemon|.|rsync://localhost:$PORT/mod/{P}/./a/ named|-R --delete $DX|-R --delete
Y65|daemon|.|localhost::mod/{P}/./a2 b|-R -- -a --port=$PORT -- -lptgoD0 --port=$PORT --files-from=-|-R --port=$PORT
EOF
}

# Tests which are skipped with openrsync, because it differs from rsync:
#   O06 O08 O09 T11 - If contents of multiple directories are synced, DST
#                     gets the attributes of an unspecified one of them
#                     (with rsync and rsyncnow, of the first one)
#   X30 X32         - Changes of attributes alone aren't found in the files
#                     from rsync daemon
#   R10 R32 Y48     - Files which match a remote wildcard cause a warning in
#                     every sync process which doesn't sync them
OPENRSYNC_SKIP=" O06 O08 O09 T11 X30 X32 R10 R32 Y48 "

#######################################################################
# Functions:

# Creates directory tree for one test in directory $1
setup() {
  local r=$1 f
  mkdir -p $r/a/sub $r/a2 $r/b $r/single "$r/sp ace/in ner" $r/empty $r/lnk/d $r/odd $r/stale $r/synced
  echo 1 > $r/a/file1; echo 22 > $r/a/sub/file2; echo xyz > $r/a2/other; echo only > $r/single/only
  echo s > "$r/sp ace/f s"; echo t > "$r/sp ace/in ner/g h"
  echo f > $r/lnk/f; echo g > $r/lnk/d/g
  ln -s f $r/lnk/l; ln -s d $r/lnk/dl; ln -s nowhere $r/lnk/dang
  ln -s a $r/adir
  for f in "x -> y" " lead" "trail " $'new\nline' "ünï" $'latin\351' 'back\slash' 'lit\#012x' "-dash" 'star*' 'q?' $'tab\tbed' '#hash' ';semi' ' ' '~tilde' '\$dollar' '"quote' "it's"; do
    # (Not every file system allows all of these names)
    { echo o > "$r/odd/$f"; } 2> /dev/null
  done
  echo old-and-much-longer > $r/stale/file1; echo e > $r/stale/extra
  cp -a $r/a/. $r/synced/

  # Destinations for testing of deletion. They contain files which don't
  # exist in a (del, named/a) and odd (delodd), and also files which do.
  mkdir -p $r/del/gonedir/deep $r/del/emptygone $r/named/a/gonedir $r/delodd/gonedir
  cp -a $r/a/. $r/del/; cp -a $r/a/. $r/named/a/
  echo x > $r/del/gone; echo x > $r/del/sub/gone2; echo x > $r/del/gonedir/deep/f
  ln -s nowhere $r/del/gonelink; ln -s sub $r/del/gonedirlink
  echo x > $r/named/a/gone; echo x > $r/named/a/gonedir/f; echo x > $r/named/a/sub/gone3; echo x > $r/named/stay
  cp -a "$r/odd/q?" "$r/odd/x -> y" "$r/odd/back\slash" $r/delodd/
  for f in 'g*ne' 'g?ne' '[g]one' 'back\gone' 'b\s*' 'lit\#012gone' $'new\ngone' ' gone' 'gone ' 'gonè' $'gon\351' 'gone -> x' '-gone' 'gonedir/g*' '#gone' ';gone' '+ gone' '- gone' '~gone'; do
    { echo x > "$r/delodd/$f"; } 2> /dev/null
  done

  # A file which replaces a directory, and a directory which replaces a file
  mkdir -p $r/rep/f2d $r/repdst/d2f/inner
  echo f > $r/rep/d2f; echo x > $r/rep/f2d/x; echo y > $r/repdst/d2f/inner/y; echo z > $r/repdst/f2d; echo g > $r/repdst/gone

  # Various permissions and modification times, to see if they get synced
  chmod 750 $r/a $r/odd; chmod 711 $r/a/sub; chmod 700 $r/a2 $r/lnk/d; chmod 640 $r/a/file1; chmod 600 $r/a2/other
  chmod 770 $r/single $r/rep; chmod 705 $r/empty "$r/sp ace"; chmod 751 $r/lnk
  find $r -mindepth 1 -exec touch -h -t 202001020304.05 {} +
  touch -t 201101010000 $r/a $r/synced $r/del $r/named/a; touch -t 201202020000 $r/a2; touch -t 201303030000 $r/a/sub $r/synced/sub $r/del/sub $r/named/a/sub
  touch -t 201404040000 $r/a/file1 $r/synced/file1 $r/del/file1 $r/named/a/file1; touch -t 201505050000 $r/odd $r/lnk $r/single $r/empty $r/rep
  touch -h -t 201606060000 $r/lnk/l $r/adir
}

# Prints the list of everything in directory $1, with permissions,
# modification times (only if older than a day, which is the case for
# everything created by function setup), file sizes and checksums
tree() {
  ruby -rfind -rdigest -e '
    Dir.chdir ARGV[0]
    Find.find(".").map(&:b).sort.each do |path|
      next if path== "."
      s= File.lstat path
      time= Time.now- s.mtime> 86400 ? s.mtime.to_i : "new"
      puts case s.ftype
        when "link" then "l %s %s -> %s" % [path.inspect, time, File.readlink(path).inspect]
        when "file" then "f %s %o %s %d %s" % [path.inspect, s.mode& 07777, time, s.size, Digest::MD5.file(path).hexdigest[0, 8]]
        else "%s %s %o %s" % [s.ftype[0], path.inspect, s.mode& 07777, time]
      end
    end
  ' "$1"
}

# Runs test $1: once with rsyncnow (in $W/m/$1/now), once with rsync (in $W/m/$1/ref)
run_test() {
  local line n g cwd args nx rx mode root a
  line=$(tests | grep "^$1|"); IFS='|' read -r n g cwd args nx rx <<<"$line"
  mkdir -p $W/m/$n
  for mode in now ref; do
    root=$W/m/$n/$mode; setup $root
    a=${args//\{R\}/$root}; a=${a//\{P\}/$n/$mode}; a=${a//\{H\}/$HDN}; a=${a//\{U\}/$USER}
    cd $root/$cwd
    eval "set -- $a"
    if [ $mode = now ]; then
      eval "timeout 60 ruby $RSYNCNOW -t 0.5 \"\$@\" $nx" > $W/m/$n/$mode.log 2>&1
    else
      eval "timeout 60 rsync -a $rx \"\$@\"" > $W/m/$n/$mode.log 2>&1
    fi
    echo $? > $W/m/$n/$mode.rc
    # With option -R and absolute SRC, $root is also a part of paths in DST
    # (and so is {P} if "/./" has no special meaning, as with openrsync)
    tree $root | sed "s#${root#/}#{R}#g; s#/$n/$mode\\([/\"]\\)#/{P}\\1#g" > $W/m/$n/$mode.tree
  done
}

# Prints the result of test $1; returns 1 if it has failed
report_test() {
  local line n g cwd args nx rx nrc rrc ok=1
  line=$(tests | grep "^$1|"); IFS='|' read -r n g cwd args nx rx <<<"$line"
  nrc=$(cat $W/m/$n/now.rc); rrc=$(cat $W/m/$n/ref.rc)
  cmp -s $W/m/$n/now.tree $W/m/$n/ref.tree || ok=0
  [ $nrc = $rrc ] || ok=0
  # If rsync has succeeded, rsyncnow must not print any errors either
  # (Openrsync warns if it can't connect to the first address of localhost)
  [ $rrc != 0 ] || ! grep -v 'warning: connect refused' $W/m/$n/now.log | grep -qE '^rsync:|[Ee]rror|warning' || ok=0

  [ "$cwd" = . ] || args="$args (in $cwd)"
  if [ $ok = 1 ]; then
    echo "ok    $n  $args${nx:+  [$nx]}"
  else
    echo "FAIL  $n  $args${nx:+  [$nx]}  (exit status: rsyncnow $nrc, rsync $rrc)"
    sed "s#$W/m/$n/now#{R}#g" $W/m/$n/now.log | grep -v '^$' | awk '!s[$0]++' | head -5 | sed 's/^/        rsyncnow: /'
    diff $W/m/$n/ref.tree $W/m/$n/now.tree | grep '^[<>]' | head -10 |
      sed 's/^</        only with rsync:   /; s/^>/        only with rsyncnow:/'
    return 1
  fi
}

# Prints the result of an extra test: name, description, status (0 = ok)
report_extra() {
  if [ $3 = 0 ]; then echo "ok    $1  $2"; else echo "FAIL  $1  $2"; return 1; fi
}

# Prints permissions and modification date of $1
attrs() {
  ruby -e 's= File.stat ARGV[0]; puts "%o %s" % [s.mode& 07777, s.mtime.strftime("%Y-%m-%d")]' "$1"
}

# Returns 0 if tests are run with openrsync
openrsync() {
  rsync --version | grep -q openrsync
}

# Prints what is left to sync from $1 to $2
left() {
  rsync -ani --delete "$1" "$2"
}

#######################################################################
# Tests which don't compare rsyncnow with rsync. Each function returns 0
# if the test has passed.

# Creates directory src with 1200+ files, unless it already exists
big_tree() {
  local d f
  [ ! -d src ] || return 0
  for d in $(seq 1 30); do
    mkdir -p src/d$d/n1/n2
    for f in $(seq 1 40); do echo "$d-$f" > src/d$d/f$f; done
    echo x > src/d$d/n1/n2/deep; ln -s f1 src/d$d/lnk
    chmod 750 src/d$d/n1; chmod 600 src/d$d/f1
    touch -t 202001020304.05 src/d$d src/d$d/f2 src/d$d/n1/n2
  done
  mkdir src/emptydir
}

# More files than the queue can hold, so that finder gets paused (or exits
# before all of its output is read). Also checks that attributes are synced.
E01() {
  big_tree
  ruby $RSYNCNOW -t 0.2 -s 3 -b 7 -q 20 src/ dst1 > E01.log 2>&1 && [ ! -s E01.log ] && [ -z "$(left src/ dst1)" ]
}

# Nothing is given to syncers if everything is already synced
E02() {
  big_tree; rsync -a src/ dst2
  ruby $RSYNCNOW -v -t 0.2 src/ dst2 > E02.log 2>&1 && ! grep -q 'running syncer' E02.log
}

# Changed and new files are found and synced
E03() {
  big_tree; rsync -a src/ dst3
  echo changed > src/d7/f9; echo new > src/d9/newfile
  ruby $RSYNCNOW -t 0.2 src/ dst3 > E03.log 2>&1 && [ -z "$(left src/ dst3)" ]
}

# Same as E01, but directory itself is synced, into DST which doesn't exist
E04() {
  big_tree
  ruby $RSYNCNOW -t 0.2 -s 4 -b 7 -q 20 src dst4 > E04.log 2>&1 && [ ! -s E04.log ] && [ -z "$(rsync -ani --delete src dst4)" ]
}

# Verbose mode works, and shows what is being done
E05() {
  mkdir -p v; echo 1 > v/file
  ruby $RSYNCNOW -v -t 0.2 v/ dst5 > E05.log 2>&1 && grep -q 'Starting finder' E05.log && grep -q '^file$' E05.log || return 1
  echo x > dst5/gone
  # (Openrsync doesn't give any special meaning to "/./")
  if openrsync; then set -- v/; else set -- -R v/./; fi
  ruby $RSYNCNOW -v --delete -t 0.2 "$@" dst5 > E05.log 2>&1 && grep -q '^deleting gone$' E05.log && ! grep -q "rsyncnow:" E05.log &&
    [ ! -e dst5/gone ]
}

# Exit status is the one of rsync if finder fails...
E06() {
  ruby $RSYNCNOW -t 0.2 nope dst6 > E06.log 2>&1; [ $? = 23 ]
}

# ... and if syncer fails (DST can't be created)
E07() {
  local rc
  mkdir -p v7; echo 1 > v7/file
  rsync -a v7/ v7/file/x > E07.log 2>&1; rc=$?
  ruby $RSYNCNOW -t 0.2 v7/ v7/file/x >> E07.log 2>&1; [ $? = $rc ] && [ $rc != 0 ]
}

# Help and examples
E08() {
  ruby $RSYNCNOW -h | grep -q '^Usage: ' && ruby $RSYNCNOW -e | grep -q '^EXAMPLES:'
}

# Syncing is done as soon as finder is done, without waiting for the timeout
E09() {
  mkdir -p v; echo 1 > v/file
  SECONDS=0
  ruby $RSYNCNOW -t 10 v/ dst9 > E09.log 2>&1 && [ -f dst9/file ] && [ $SECONDS -lt 5 ]
}

# Runs rsyncnow with options $1 on three sources, using a wrapper for rsync
# which logs when each finder starts and ends. Prints that log in one line.
finders_log() {
  mkdir -p f1 f2 f3; echo 1 > f1/a; echo 2 > f2/b; echo 3 > f3/c
  cat > rsync-wrapper <<EOF
#!/bin/sh
case " \$* " in *" --dry-run "*)
  echo start >> $PWD/finders.log; rsync "\$@"; rc=\$?; sleep 0.5; echo end >> $PWD/finders.log; exit \$rc
esac
exec rsync "\$@"
EOF
  chmod +x rsync-wrapper; rm -f finders.log
  ruby $RSYNCNOW -t 0.2 -r ./rsync-wrapper $1 f1/ f2/ f3/ fdst > finders.out 2>&1 || return 1
  [ -f fdst/a ] && [ -f fdst/b ] && [ -f fdst/c ] || return 1
  echo $(cat finders.log)
}

# Number of finders running at the same time is limited with option -f
E10() {
  [ "$(finders_log '-f 1')" = "start end start end start end" ]
}

E11() {
  local log=$(finders_log '-f 2')
  [[ $log == "start start end "* ]] && [ "$(echo $log | tr ' ' '\n' | grep -c start)" = 3 ]
}

# By default there is one finder for every source
E12() {
  [ "$(finders_log '')" = "start start start end end end" ]
}

# Deleting more files than the queue can hold
E13() {
  local d f
  big_tree; rsync -a src/ dst13
  for d in $(seq 1 30); do
    for f in $(seq 1 10); do echo x > dst13/d$d/gone$f; done
    mkdir -p dst13/d$d/n1/gonedir/deep; echo x > dst13/d$d/n1/gonedir/deep/f
  done
  mkdir -p dst13/gonetop/x; echo x > dst13/gonetop/x/f; echo new > src/d3/new13
  ruby $RSYNCNOW -t 0.2 --delete -s 2 -b 7 -q 20 src/ dst13 > E13.log 2>&1 && [ ! -s E13.log ] && [ -z "$(left src/ dst13)" ]
}

# Option --delete is refused if sources are synced into the same directory
E14() {
  mkdir -p m1 m2 mdst; echo 1 > m1/a; echo 2 > m2/b; echo x > mdst/stay
  ruby $RSYNCNOW -t 0.2 --delete m1/ m2/ mdst > E14.log 2>&1
  [ $? = 1 ] && grep -q 'Option --delete' E14.log && [ "$(ls mdst)" = stay ]
}

# Deleting doesn't change the attributes of DST
E15() {
  mkdir -p p/a/sub pdst/a/sub; echo 1 > p/a/sub/f; cp -a p/a/sub/f pdst/a/sub/; echo x > pdst/a/sub/gone
  chmod 755 p; chmod 700 pdst; touch -t 200101010000 pdst
  ruby $RSYNCNOW -t 0.2 --delete p/a pdst > E15.log 2>&1 && [ ! -e pdst/a/sub/gone ] &&
    [ "$(attrs pdst)" = "700 2001-01-01" ]
}

# With option -R, --delete is refused if sources which are relative to
# different directories are synced into the same directory
E16() {
  # (Openrsync doesn't give any special meaning to "/./")
  ! openrsync || return 0
  mkdir -p m1 m2 mdst; echo 1 > m1/a; echo 2 > m2/b; echo x > mdst/stay
  ruby $RSYNCNOW -t 0.2 -R --delete m1/./ m2/./ mdst > E16.log 2>&1
  [ $? = 1 ] && grep -q 'Option --delete' E16.log && [ "$(ls mdst)" = stay ]
}

# Same as E01, with option -R
E17() {
  big_tree
  ruby $RSYNCNOW -R -t 0.2 -s 3 -b 7 -q 20 src/ dst17 > E17.log 2>&1 && [ ! -s E17.log ] && [ -z "$(rsync -aniR --delete src/ dst17)" ]
}

# Same as E13, with option -R and directory itself as SRC
E18() {
  local d
  big_tree; rsync -aR src dst18
  for d in $(seq 1 30); do
    echo x > dst18/src/d$d/gone; mkdir -p dst18/src/d$d/n1/gonedir/deep; echo x > dst18/src/d$d/n1/gonedir/deep/f
  done
  chmod 700 dst18; touch -t 200101010000 dst18
  ruby $RSYNCNOW -R -t 0.2 --delete -b 7 -q 20 src dst18 > E18.log 2>&1 && [ ! -s E18.log ] &&
    [ -z "$(rsync -aniR --delete src dst18)" ] && [ "$(attrs dst18)" = "700 2001-01-01" ]
}

# Invalid arguments are reported, with exit status 1
E19() {
  local out o
  mkdir -p v; echo 1 > v/file
  out=$(ruby $RSYNCNOW 2>&1); [ $? = 1 ] && [[ $out == Usage:* ]] || return 1
  out=$(ruby $RSYNCNOW dst19 2>&1); [ $? = 1 ] && [[ $out == Usage:* ]] || return 1
  out=$(ruby $RSYNCNOW --nosuchoption v/ dst19 2>&1); [ $? = 1 ] && [[ $out != *getoptlong* ]] || return 1
  for o in '-f 0' '-s 0' '-b 0' '-q 0' '-t 0' '-s x' '-b 5x' '-s 1.5' '-t 1s'; do
    out=$(timeout 10 ruby $RSYNCNOW $o v/ dst19 2>&1); [ $? = 1 ] && [[ $out == *'must be greater than 0' ]] || return 1
  done
  out=$(ruby $RSYNCNOW -r ./nosuchrsync v/ dst19 2>&1); [ $? = 1 ] && [[ $out == "Can't run rsync"* ]] && [ ! -e dst19 ]
}

# If rsyncnow is terminated, rsync processes don't keep running (the
# finder is paused at that moment, because its queue is full and the
# syncer isn't done)
E20() {
  local pid rc
  big_tree
  cat > slow-syncer <<EOF
#!/bin/sh
case " \$* " in *" --dry-run "*|*" --version "*) exec rsync "\$@" ;; esac
exec sleep 20
EOF
  chmod +x slow-syncer
  ruby $RSYNCNOW -r ./slow-syncer -t 30 -q 5 -b 5 src/ dst20.$$ > E20.log 2>&1 & pid=$!
  sleep 2; kill -TERM $pid; wait $pid; rc=$?
  sleep 0.5
  if pgrep -f "dst20\.$$" > /dev/null; then
    pkill -CONT -f "dst20\.$$"; pkill -f "dst20\.$$"
    return 1
  fi
  [ $rc = 143 ]
}

# Items without changes, which finder prints with option -ii, are not synced
E21() {
  big_tree; rsync -a src/ dst21
  ruby $RSYNCNOW -v -t 0.2 src/ dst21 -- -a -ii > E21.log 2>&1 && ! grep -q 'running syncer' E21.log
}

# A directory in the root directory as SRC (like "/data"). It is the one
# which the work directory is in, with filters for syncing only src22.
# (Only src22 is compared, because directories above it can change anytime.)
E22() {
  local dir=$(pwd -P)/src22 top part p= f=
  mkdir -p src22/sub; echo 1 > src22/file; echo 22 > src22/sub/file2; chmod 750 src22/sub
  top=/$(echo "$dir" | cut -d/ -f2)
  for part in $(echo "${dir#/}" | tr / ' '); do p="$p/$part"; f="$f --include=$p/"; done
  f="$f --include=$dir/*** --exclude=*"
  rsync -a $f $top ref22 > E22.log 2>&1 || return 1
  ruby $RSYNCNOW -t 0.2 $top $dir/../now22 -- -a $f >> E22.log 2>&1 && [ ! -s E22.log ] &&
    [ -f now22$dir/sub/file2 ] && [ -z "$(left ref22$dir/ now22$dir/)" ]
}

# Versions of rsync which print the changes in a different format are refused
E23() {
  local out
  mkdir -p v; echo 1 > v/file
  printf '#!/bin/sh\necho "rsync  version 2.6.9  protocol version 29"\n' > old-rsync; chmod +x old-rsync
  out=$(ruby $RSYNCNOW -r ./old-rsync v/ dst23 2>&1); [ $? = 1 ] && [[ $out == *'3.0.0 or newer'* ]] && [ ! -e dst23 ]
}

# Batch is synced when the timeout is reached, counting from its first
# path, even if finder keeps finding paths more often than that
E24() {
  local i
  mkdir -p slow; for i in 1 2 3 4 5 6 7 8; do echo $i > slow/f$i; done
  cat > slow-finder <<EOF
#!/bin/sh
case " \$* " in *" --dry-run "*)
  rsync "\$@" | while IFS= read -r line; do printf '%s\n' "\$line"; sleep 0.5; done; exit 0
esac
exec rsync "\$@"
EOF
  chmod +x slow-finder
  ruby $RSYNCNOW -v -r ./slow-finder -b 100 -t 1.2 slow/ dst24 > E24.log 2>&1 && [ -z "$(left slow/ dst24)" ] &&
    [ "$(grep -c 'timeout reached' E24.log)" -ge 2 ]
}

# Runs rsyncnow with the arguments, using a wrapper for rsync which makes
# syncing and deleting slower. It logs when each process which syncs (s) or
# deletes (d) files starts (+) and ends (-).
slow_syncers() {
  cat > slow-syncers <<EOF
#!/bin/sh
case " \$* " in
  *" --dry-run "*) exec rsync "\$@" ;;
  *" --delete "*) kind=d ;;
  *" --files-from=- "*|*" --include-from=- "*) kind=s ;;
  *) exec rsync "\$@" ;;
esac
echo \$kind+ >> $PWD/syncers.log; sleep 1; rsync "\$@"; rc=\$?; echo \$kind- >> $PWD/syncers.log; exit \$rc
EOF
  chmod +x slow-syncers; rm -f syncers.log
  ruby $RSYNCNOW -t 0.2 -r ./slow-syncers "$@"
}

# All syncers run at the same time, but if DST doesn't exist, only after the
# first one is done (because it creates DST)
E25() {
  local i
  mkdir -p par dst25; for i in 1 2 3 4 5; do echo $i > par/f$i; done
  slow_syncers -s 5 -b 1 par/ dst25 > E25.log 2>&1 && [ -z "$(left par/ dst25)" ] &&
    [ "$(echo $(cat syncers.log))" = "s+ s+ s+ s+ s+ s- s- s- s- s-" ] || return 1
  slow_syncers -s 5 -b 1 par/ new25 >> E25.log 2>&1 && [ -z "$(left par/ new25)" ] &&
    [ "$(echo $(cat syncers.log))" = "s+ s- s+ s+ s+ s+ s- s- s- s-" ]
}

# Files which replace directories, while the contents of those directories
# are being deleted. Openrsync can't do both at the same time.
E26() {
  local i
  for i in 1 2 3 4 5 6; do
    mkdir -p rep26/r$i/f2d dst26/r$i/d2f/inner
    echo f > rep26/r$i/d2f; echo x > rep26/r$i/f2d/x
    echo y > dst26/r$i/d2f/inner/y; echo z > dst26/r$i/f2d; echo g > dst26/r$i/gone
  done
  slow_syncers --delete -s 2 -b 6 rep26/ dst26 > E26.log 2>&1 && [ ! -s E26.log ] && [ -z "$(left rep26/ dst26)" ] || return 1
  ! openrsync || awk '/s\+/ {s++} /s-/ {s--} /d\+/ {d++} /d-/ {d--} s> 0 && d> 0 {bad= 1} END {exit bad}' syncers.log
}

extras="E01:More_files_than_queue_size E02:Nothing_to_do_when_synced E03:Changes_are_synced
  E04:Directory_into_new_DST E05:Verbose_mode E06:Exit_status_of_finder E07:Exit_status_of_syncer
  E08:Help_and_examples E09:No_waiting_when_finder_is_done E10:One_finder_at_a_time
  E11:Two_finders_at_a_time E12:One_finder_per_source_by_default
  E13:More_deletions_than_queue_size E14:Delete_with_sources_in_same_directory
  E15:Delete_keeps_attributes_of_DST E16:Relative_delete_with_sources_in_same_directory
  E17:Relative_with_more_files_than_queue_size E18:Relative_with_more_deletions_than_queue_size
  E19:Invalid_arguments E20:No_processes_left_when_terminated E21:Unchanged_items_are_not_synced
  E22:Directory_in_root_directory_as_SRC E23:Old_rsync_is_refused E24:Timeout_applies_to_whole_batch
  E25:Syncers_run_at_the_same_time E26:Files_replace_directories_while_deleting"

#######################################################################
# Run the tests:

# Internal: run a single test (used for running the tests in parallel)
if [ "${1:-}" = --run-test ]; then
  run_test "$2"
  exit
fi

keep=0; selected=
for arg; do
  case $arg in
    -k) keep=1 ;;
    -h|--help) sed -n '3,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    -*) echo "Unknown option $arg" >&2; exit 2 ;;
    *) selected="$selected $arg" ;;
  esac
done

# Returns 0 if test $1 from group $2 should be run
wanted() {
  [ -z "$selected" ] || [[ " $selected " == *" $1 "* ]] || [[ " $selected " == *" $2 "* ]]
}

for cmd in ruby rsync pgrep; do
  command -v $cmd > /dev/null || { echo "Command $cmd is required for running the tests" >&2; exit 2; }
done

W=${TMPDIR:-/tmp}
export W=$(mktemp -d "${W%/}/rsyncnow-test.XXXXXX") HDN=
HD=; DPID=
cleanup() {
  [ -z "$DPID" ] || { kill $DPID; wait $DPID; } 2> /dev/null
  [ -z "$HD" ] || rm -rf "${HD:?}"
  if [ $keep = 1 ]; then echo "Work directory: $W"; else rm -rf "${W:?}"; fi
}
trap cleanup EXIT
mkdir -p $W/m $W/one/sub $W/extra $W/bin

# The rsync to test with is made the first one in PATH, so that it is used
# by everything (rsyncnow, reference runs of rsync, checks of the results)
if [ -n "${RSYNCNOW_TEST_RSYNC:-}" ]; then
  ln -s "$(command -v "$RSYNCNOW_TEST_RSYNC")" $W/bin/rsync || exit 2
fi
export PATH=$W/bin:$PATH
echo "Testing with $(command -v rsync): $(rsync --version | head -n 1)"
skip=
if openrsync; then
  skip=$OPENRSYNC_SKIP
  echo "Skipping tests$skip(openrsync differs from rsync, see the list in $0)"
fi
echo 1 > $W/one/file1; echo 22 > $W/one/sub/file2

# Prints names of the tests from group $1 which should be run
wanted_from() {
  tests | while IFS='|' read -r n g rest; do
    [[ $skip != *" $n "* ]] && [ $g = $1 ] && wanted $n $g && echo $n
  done
}

groups=" local extra "

# Group ssh needs ssh to localhost that works without asking anything.
# Otherwise a stand-in for ssh is used: it ignores the options and the host,
# and runs the command locally with a shell, in the home directory.
if [ -n "$(wanted_from ssh)" ]; then
  if ! ssh -o BatchMode=yes -o ConnectTimeout=5 localhost 'command -v rsync' > /dev/null 2>&1; then
    echo "Using a stand-in for ssh ('ssh -o BatchMode=yes localhost' doesn't work)"
    cat > $W/bin/ssh <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
  case $1 in
    -[bcDEeFIiJLlmOopQRSWw]) shift 2 ;;
    -*) shift ;;
    *) break ;;
  esac
done
shift
cd "$HOME" && exec /bin/sh -c "$*"
EOF
    chmod +x $W/bin/ssh
  fi
  HD=$(mktemp -d "$HOME/rsyncnow-test.XXXXXX"); HDN=$(basename $HD)
  cp -a $W/one/. $HD/
  groups="$groups ssh "
fi

# Group daemon needs rsync daemon
if [ -n "$(wanted_from daemon)" ]; then
  cat > $W/rsyncd.conf <<EOF
port = $PORT
address = 127.0.0.1
use chroot = no
log file = $W/rsyncd.log
pid file = $W/rsyncd.pid
[mod]
path = $W/m
read only = no
[one]
path = $W/one
read only = yes
EOF
  # (Daemon is started again if it has exited, which happens if the port
  # was in use until a moment ago)
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do
    kill -0 $DPID 2> /dev/null || { rsync --daemon --no-detach --config=$W/rsyncd.conf < /dev/null & DPID=$!; }
    rsync rsync://localhost:$PORT/ > /dev/null 2>&1 && { groups="$groups daemon "; break; }
    sleep 0.2
  done
  [[ $groups == *" daemon "* ]] || echo "Skipping group daemon (can't start rsync daemon on port $PORT)"
fi

# Names of the tests to run from group $1
names() {
  [[ $groups != *" $1 "* ]] || wanted_from $1
}

# Number of concurrent ssh tests is low because sshd limits the number of
# connections which aren't authenticated yet (option MaxStartups)
names local  | xargs -r -P $JOBS -n1 "$BASH" "$0" --run-test & p1=$!
names ssh    | xargs -r -P 4     -n1 "$BASH" "$0" --run-test & p2=$!
names daemon | xargs -r -P $JOBS -n1 "$BASH" "$0" --run-test & p3=$!
wait $p1 $p2 $p3

passed=0; failed=0
for n in $(names local; names ssh; names daemon); do
  if report_test $n; then passed=$((passed+1)); else failed=$((failed+1)); fi
done

cd $W/extra
for extra in $extras; do
  n=${extra%%:*}; desc=${extra#*:}
  wanted $n extra || continue
  $n; if report_extra $n "${desc//_/ }" $?; then passed=$((passed+1)); else failed=$((failed+1)); fi
done

echo
echo "Passed: $passed, failed: $failed"
[ $failed = 0 ] && [ $passed != 0 ]
