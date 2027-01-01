#!/bin/sh
# cp opens libattr only for a file that has extended attributes,
# and without the library says that it can't preserve them.

# Copyright (C) 2027 Free Software Foundation, Inc.

# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

. "${srcdir=.}/tests/init.sh"; path_prepend_ ./src
print_ver_ cp

grep '^#define USE_XATTR 1' $CONFIG_HEADER > /dev/null ||
  skip_ "built without xattr support"

echo a > a || framework_failure_
mkdir lib || framework_failure_
: > lib/libattr.so.1 || framework_failure_
without_libattr="env LD_LIBRARY_PATH=$PWD/lib"

# No attributes: nobody misses the library.
$without_libattr cp -a --preserve=xattr a b 2> err || fail=1
compare /dev/null err || fail=1

# An ACL is no reason to open it, and is copied.
if setfacl -m user:bin:rw- a 2> /dev/null; then
  $without_libattr cp -a --preserve=xattr a c 2> err || fail=1
  compare /dev/null err || fail=1
  (getfacl -c a; getfacl -c c) > acls || framework_failure_
  test $(grep -c '^user:bin:rw-' acls) = 2 || { cat acls; fail=1; }
fi

setfattr -n user.foo -v bar a || skip_ "failed to set xattr of file"

# cp -a goes on, and says so once.
mkdir d || framework_failure_
cp a b || framework_failure_
setfattr -n user.foo -v bar b || framework_failure_
$without_libattr cp -a a b d 2> err || fail=1
compare a d/a || fail=1
test $(wc -l < err) = 1 || { cat err; fail=1; }
grep '^cp: cannot preserve extended attributes: .*libattr\.so\.1' err || fail=1

# If attributes were asked for, it fails.
returns_ 1 $without_libattr cp --preserve=xattr a e 2> err || fail=1
grep '^cp: cannot preserve extended attributes: .*libattr\.so\.1' err || fail=1

# With the library they are there.
cp -a a f || fail=1
getfattr -n user.foo f | grep '^user.foo="bar"' || fail=1

Exit $fail
