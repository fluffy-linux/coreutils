#!/bin/sh
# Test df -i --total where a file system's inode count is unknown, as
# erofs gives it: f_files all ones, f_ffree all ones less its inodes.
# This test is skipped on systems that lack LD_PRELOAD support; that's fine.

# Copyright (C) 2026 Free Software Foundation, Inc.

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
print_ver_ df
require_gcc_shared_

# Protect against inaccessible remote mounts etc.
timeout 10 df . || skip_ "df fails"

# Every file system's inodes as erofs's statfs gives them.
cat > k.c <<'EOF' || framework_failure_
#define _GNU_SOURCE
#include <stdio.h>
#include <errno.h>
#include <sys/statvfs.h>
#include <dlfcn.h>

int statvfs (const char *file, struct statvfs *buf)
{
  static int (*statvfs_func) (const char *, struct statvfs *);

  /* get reference to original (libc provided) statvfs */
  if (!statvfs_func)
    {
      statvfs_func = (int (*) (const char *, struct statvfs *))
                     dlsym (RTLD_NEXT, "statvfs");
      if (!statvfs_func)
        {
          fprintf (stderr, "Failed to find statvfs()\n");
          errno = ESRCH;
          return -1;
        }
      /* Prove that LD_PRELOAD works. */
      fclose (fopen ("x", "w"));
    }

  int ret = statvfs_func (file, buf);
  if (ret == 0)
    {
      buf->f_files = -1;
      buf->f_ffree = buf->f_favail = (fsfilcnt_t) -1 - 26;
    }
  return ret;
}
EOF

# Then compile/link it:
gcc_shared_ k.c k.so \
  || skip_ 'failed to build statvfs shared library'

LD_PRELOAD=$LD_PRELOAD:./k.so df -i --total -P . > out || fail=1
test -f x || skip_ "internal test failure: maybe LD_PRELOAD doesn't work?"
cat out

# Free inodes out of an unknown total are unknown too, and add nothing
# to the totals: '.' shows none of its counts, and the totals are of no
# file system.
cat <<\EOF > exp || framework_failure_
- - - -
0 0 0 -
EOF
sed 1d out | awk '{print $2, $3, $4, $5}' > fields || framework_failure_
compare exp fields || fail=1

Exit $fail
