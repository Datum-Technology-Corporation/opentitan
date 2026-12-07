#!/usr/bin/env bash
# Copyright lowRISC contributors (OpenTitan project).
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Build step for the iSim tool configuration (isim.hjson).
#
#   isim_build.sh <build_dir> <isim argument>...
#
# FuseSoC's file list (the `-f <sv_flist>` among the arguments) carries the
# DPI C sources (cryptoc_dpi, ...) beside the SystemVerilog.  iSim analyses
# SystemVerilog only, so this script splits the list:
#
#   * every .c / .cc / .cpp entry is compiled into ONE shared object,
#     <build_dir>/isim_dpi.so, which the run step loads with +sv_lib=;
#   * the rest becomes <build_dir>/isim_sv.f, handed to `isim -c`.
#
# CHECKPOINTS.  iSim refuses a checkpoint while a loaded DPI library has not
# said what state it holds (ISIM-CKPT-FOREIGN-NO-CALLBACKS, naming it).  A
# block with NO DPI C source still gets an isim_dpi.so (so +sv_lib= stays
# unconditional), and that library holds nothing: it is built from
# isim_dpi_stateless.c alone, which declares it stateless through the
# install's isim_ckpt.h.  A block WITH DPI C sources gets exactly its own C:
# those models hold real state, nothing here declares them stateless, and
# iSim keeps refusing checkpoints naming the library until the model
# registers save/restore callbacks of its own (or the user accepts the loss
# with `isim -checkpoint-allow isim_dpi.so`).
#
# `-ccflag <flag>` among the arguments goes to that C compile (include
# directories, libraries a block's C model needs), never to isim.
#
# Run from the file list's own directory (sim.mk does: `cd {sv_flist_gen_dir}`),
# so relative entries resolve exactly as FuseSoC wrote them.
set -euo pipefail

build_dir="$1"; shift
args=()
cc_extra=()
flist=""
while [ $# -gt 0 ]; do
  if [ "$1" = "-f" ] && [ $# -ge 2 ]; then
    flist="$2"; shift 2
    continue
  fi
  # `-ccflag <flag>`: for the DPI C compile, not for isim (a block's
  # <tool>_..._build_opts mode, e.g. aes_model_sim_opts.hjson's -lcrypto).
  if [ "$1" = "-ccflag" ] && [ $# -ge 2 ]; then
    cc_extra+=("$2"); shift 2
    continue
  fi
  args+=("$1"); shift
done
[ -n "$flist" ] || { echo "isim_build.sh: no -f <file list> among the arguments" >&2; exit 2; }

isim_bin="$(command -v isim)" || { echo "isim_build.sh: isim is not on PATH" >&2; exit 2; }
isim_inc="$(cd "$(dirname "$isim_bin")/../include" && pwd)"

sv_f="$build_dir/isim_sv.f"
c_srcs=()
c_incs=("-I$isim_inc" "-I$build_dir/src/lowrisc_dv_secded_enc_0")
: > "$sv_f"
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    *.c|*.cc|*.cpp)
      c_srcs+=("$line")
      c_incs+=("-I$(dirname "$line")")
      ;;
    *)
      printf '%s\n' "$line" >> "$sv_f"
      ;;
  esac
done < "$flist"

if [ ${#c_srcs[@]} -gt 0 ]; then
  cc="${CC:-cc}"
  echo "isim_build.sh: compiling ${#c_srcs[@]} DPI C source(s) into $build_dir/isim_dpi.so"
  "$cc" -shared -fPIC -O2 "${c_incs[@]}" -o "$build_dir/isim_dpi.so" "${c_srcs[@]}" ${cc_extra[@]+"${cc_extra[@]}"}
else
  # No DPI C: a library that keeps the run step's +sv_lib= unconditional and
  # holds nothing -- so it says so (isim_dpi_stateless.c), against the
  # isim_ckpt.h of the install on PATH.  An install older than that header
  # gets the bare empty library: iSim then refuses checkpoints naming it.
  stateless_c="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/isim_dpi_stateless.c"
  if [ -f "$isim_inc/isim_ckpt.h" ]; then
    echo "isim_build.sh: no DPI C source; $build_dir/isim_dpi.so declares itself stateless (isim_ckpt.h)"
    "${CC:-cc}" -shared -fPIC -O2 "-I$isim_inc" -o "$build_dir/isim_dpi.so" "$stateless_c"
  else
    echo "isim_build.sh: no DPI C source, and $isim_inc has no isim_ckpt.h: $build_dir/isim_dpi.so is empty and iSim will refuse checkpoints naming it"
    "${CC:-cc}" -shared -fPIC -o "$build_dir/isim_dpi.so" -x c /dev/null
  fi
fi

exec isim "${args[@]}" -f "$sv_f"
