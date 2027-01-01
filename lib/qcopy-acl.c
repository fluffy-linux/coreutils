/* Copy access control list from one file to another.  -*- coding: utf-8 -*-

   Copyright (C) 2002-2003, 2005-2026 Free Software Foundation, Inc.

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.

   Written by Paul Eggert, Andreas Grünbacher, and Bruno Haible.  */

#include <config.h>

#include "acl.h"

#include "acl-internal.h"

#if USE_LINUX_XATTR

# include <dirent.h>
# include <linux/limits.h>

/* Copy the extended attribute ATTR, an ACL, if the source file has it.
   The other arguments and the result are those of qcopy_acl.  */

static int
copy_acl_xattr (const char *attr, const char *src_name, int source_desc,
                const char *dst_name, int dest_desc)
{
  char value[XATTR_SIZE_MAX];
  ssize_t size = (source_desc != -1
                  ? fgetxattr (source_desc, attr, value, sizeof value)
                  : getxattr (src_name, attr, value, sizeof value));
  if (size < 0)
    return errno == ENODATA || !acl_errno_valid (errno) ? 0 : -2;
  return (dest_desc != -1
          ? fsetxattr (dest_desc, attr, value, size, 0)
          : setxattr (dst_name, attr, value, size, 0));
}

#endif

/* Copy access control lists from one file to another. If SOURCE_DESC is
   a valid file descriptor, use file descriptor operations, else use
   filename based operations on SRC_NAME. Likewise for DEST_DESC and
   DST_NAME.
   MODE should be the source file's st_mode.
   If access control lists are not available, fchmod the target file to
   MODE.  Also sets the non-permission bits of the destination file
   (S_ISUID, S_ISGID, S_ISVTX) to those from MODE if any are set.
   Return 0 if successful.
   Return -2 and set errno for an error relating to the source file.
   Return -1 and set errno for an error relating to the destination file.  */

int
qcopy_acl (const char *src_name, int source_desc, const char *dst_name,
           int dest_desc, mode_t mode)
{
  int ret;

#if USE_LINUX_XATTR
  /* chmod first: it also sets the higher mode bits, and could overwrite an
     ACL.  */
  ret = chmod_or_fchmod (dst_name, dest_desc, mode);
  if (ret == 0)
    ret = copy_acl_xattr (XATTR_NAME_POSIX_ACL_ACCESS, src_name, source_desc,
                          dst_name, dest_desc);
  if (ret == 0 && S_ISDIR (mode))
    ret = copy_acl_xattr (XATTR_NAME_POSIX_ACL_DEFAULT, src_name, source_desc,
                          dst_name, dest_desc);
  if (ret == 0)
    ret = copy_acl_xattr (XATTR_NAME_NFSV4_ACL, src_name, source_desc,
                          dst_name, dest_desc);

  /* Copying can fail with EOPNOTSUPP even when the source
     permissions are trivial (Bug#78328).  Don't report an error
     in this case, as the chmod_or_fchmod suffices.  */
  if (ret == -1 && errno == EOPNOTSUPP)
    {
      /* fdfile_has_aclinfo cares only about DT_DIR, _GL_DT_NOTDIR,
         and DT_LNK (but DT_LNK is not possible here),
         so use _GL_DT_NOTDIR | DT_UNKNOWN for other file types.  */
      int flags = S_ISDIR (mode) ? DT_DIR : _GL_DT_NOTDIR | DT_UNKNOWN;

      struct aclinfo ai;
      if (!fdfile_has_aclinfo (source_desc, src_name, &ai, flags))
        ret = 0;
      aclinfo_free (&ai);
      errno = EOPNOTSUPP;
    }
#else
  struct permission_context ctx;
  if (get_permissions (src_name, source_desc, mode, &ctx) != 0)
    return -2;

  ret = set_permissions (&ctx, dst_name, dest_desc);

  free_permission_context (&ctx);
#endif
  return ret;
}
