// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// iSim only (isim_build.sh).  The whole of the DPI library isim_build.sh
// builds for a block whose FuseSoC file list has NO DPI C source: that
// library exists only so the run step's `+sv_lib=` stays unconditional, and
// it holds nothing.  iSim refuses a checkpoint while a loaded library has not
// said whether it holds state (ISIM-CKPT-FOREIGN-NO-CALLBACKS), and only the
// library itself may say it is stateless -- so this one says so, through the
// isim_ckpt.h of the iSim install that builds it.
//
//   ISIM_CKPT_F_STATELESS  nothing is held across calls (there are no calls);
//   ISIM_CKPT_F_DISK       nothing in it is an address or a file descriptor,
//                          so a checkpoint on disk restored in a new process
//                          is just as complete.
//
// NEVER compile this into a library that has DPI C sources: those hold real
// state (a model's statics, its heap) and must register save/restore
// callbacks of their own -- until they do, iSim refuses checkpoints naming
// them, which is the correct answer.  isim_build.sh compiles this file only
// when the file list has no .c/.cc/.cpp entry.
//
// iSim calls isim_ckpt_init when it loads the library; the library imports
// nothing from iSim.
#include "isim_ckpt.h"

ISIM_CKPT_INIT_EXPORT const isim_ckpt_client* isim_ckpt_init(void);
ISIM_CKPT_INIT_EXPORT const isim_ckpt_client* isim_ckpt_init(void) {
  static const isim_ckpt_client client = {
      ISIM_CKPT_API_VERSION,
      sizeof(isim_ckpt_client),
      "opentitan_isim_dpi_empty",
      1,
      ISIM_CKPT_F_STATELESS | ISIM_CKPT_F_DISK,
      0,  // save: none (stateless)
      0,  // restore: none (stateless)
      0,
  };
  return &client;
}
