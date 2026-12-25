///|
/// Extracts one 16-byte block from `kb` at byte offset `off` into eight u16 bit-planes.
/// Returns 8 `UInt32` values each masked to `0xFFFF` (upstream `Word for u16` `bitslice`).
fn bitslice_key_u16(kb : FixedArray[Byte], off : Int32) -> FixedArray[UInt32] {
  let t0 = kb.unsafe_get(off + 0).to_uint() |
    (kb.unsafe_get(off + 2).to_uint() << 8)
  let t1 = kb.unsafe_get(off + 4).to_uint() |
    (kb.unsafe_get(off + 6).to_uint() << 8)
  let t2 = kb.unsafe_get(off + 8).to_uint() |
    (kb.unsafe_get(off + 10).to_uint() << 8)
  let t3 = kb.unsafe_get(off + 12).to_uint() |
    (kb.unsafe_get(off + 14).to_uint() << 8)
  let t4 = kb.unsafe_get(off + 1).to_uint() |
    (kb.unsafe_get(off + 3).to_uint() << 8)
  let t5 = kb.unsafe_get(off + 5).to_uint() |
    (kb.unsafe_get(off + 7).to_uint() << 8)
  let t6 = kb.unsafe_get(off + 9).to_uint() |
    (kb.unsafe_get(off + 11).to_uint() << 8)
  let t7 = kb.unsafe_get(off + 13).to_uint() |
    (kb.unsafe_get(off + 15).to_uint() << 8)
  let v0 = (t1 ^ (t0 >> 1)) & 0x00005555U
  let v1 = t1 ^ v0
  let v2 = t0 ^ (v0 << 1)
  let v3 = (t3 ^ (t2 >> 1)) & 0x00005555U
  let v4 = t3 ^ v3
  let v5 = t2 ^ (v3 << 1)
  let v6 = (t5 ^ (t4 >> 1)) & 0x00005555U
  let v7 = t5 ^ v6
  let v8 = t4 ^ (v6 << 1)
  let v9 = (t7 ^ (t6 >> 1)) & 0x00005555U
  let v10 = t7 ^ v9
  let v11 = t6 ^ (v9 << 1)
  let v12 = (v5 ^ (v2 >> 2)) & 0x00003333U
  let v13 = v5 ^ v12
  let v14 = v2 ^ (v12 << 2)
  let v15 = (v4 ^ (v1 >> 2)) & 0x00003333U
  let v16 = v4 ^ v15
  let v17 = v1 ^ (v15 << 2)
  let v18 = (v11 ^ (v8 >> 2)) & 0x00003333U
  let v19 = v11 ^ v18
  let v20 = v8 ^ (v18 << 2)
  let v21 = (v10 ^ (v7 >> 2)) & 0x00003333U
  let v22 = v10 ^ v21
  let v23 = v7 ^ (v21 << 2)
  let v24 = (v20 ^ (v14 >> 4)) & 0x00000F0FU
  let v25 = v20 ^ v24
  let v26 = v14 ^ (v24 << 4)
  let v27 = (v23 ^ (v17 >> 4)) & 0x00000F0FU
  let v28 = v23 ^ v27
  let v29 = v17 ^ (v27 << 4)
  let v30 = (v19 ^ (v13 >> 4)) & 0x00000F0FU
  let v31 = v19 ^ v30
  let v32 = v13 ^ (v30 << 4)
  let v33 = (v22 ^ (v16 >> 4)) & 0x00000F0FU
  let v34 = v22 ^ v33
  let v35 = v16 ^ (v33 << 4)
  let out = FixedArray::make(8, 0U)
  out.unsafe_set(0, v26)
  out.unsafe_set(1, v29)
  out.unsafe_set(2, v32)
  out.unsafe_set(3, v35)
  out.unsafe_set(4, v25)
  out.unsafe_set(5, v28)
  out.unsafe_set(6, v31)
  out.unsafe_set(7, v34)
  out
}

///|
/// Applies the bitsliced Boyar-Peralta-Calik S-box circuit to eight u16 words at `off`.
fn ks_sub_bytes(a : FixedArray[UInt32], off : Int32) -> Unit {
  let s0 = a.unsafe_get(off + 0)
  let s1 = a.unsafe_get(off + 1)
  let s2 = a.unsafe_get(off + 2)
  let s3 = a.unsafe_get(off + 3)
  let s4 = a.unsafe_get(off + 4)
  let s5 = a.unsafe_get(off + 5)
  let s6 = a.unsafe_get(off + 6)
  let s7 = a.unsafe_get(off + 7)
  let v36 = s4 ^ s2
  let v37 = s7 ^ s1
  let v38 = v37 ^ v36
  let v39 = s3 ^ v38
  let v40 = v39 ^ s2
  let v41 = v38 & v40
  let v42 = v40 ^ s0
  let v43 = v39 ^ s6
  let v44 = s7 ^ s4
  let v45 = v43 ^ v44
  let v46 = v44 & v45
  let v47 = s0 ^ v45
  let v48 = s7 ^ s2
  let v49 = s6 ^ s5
  let v50 = v40 ^ v49
  let v51 = v50 ^ v45
  let v52 = v36 & v51
  let v53 = v52 ^ v46
  let v54 = v50 ^ v48
  let v55 = v48 & v50
  let v56 = v55 ^ v46
  let v57 = v49 ^ v45
  let v58 = v37 ^ v57
  let v59 = v37 & v57
  let v60 = s7 ^ v57
  let v61 = v49 ^ s0
  let v62 = v61 ^ s4
  let v63 = v62 & s0
  let v64 = v63 ^ v41
  let v65 = v64 ^ v56
  let v66 = v65 ^ v54
  let v67 = v61 ^ s7
  let v68 = v67 & v47
  let v69 = v68 ^ v59
  let v70 = v69 ^ v56
  let v71 = v70 ^ v60
  let v72 = v61 ^ s1
  let v73 = v72 & v61
  let v74 = v73 ^ v59
  let v75 = v74 ^ v53
  let v76 = v75 ^ v58
  let v77 = v72 ^ v48
  let v78 = v77 & v42
  let v79 = v78 ^ v41
  let v80 = v79 ^ v43
  let v81 = v80 ^ v53
  let v82 = v81 & v76
  let v83 = v71 ^ v82
  let v84 = v66 ^ v82
  let v85 = v81 ^ v66
  let v86 = v85 & v83
  let v87 = v86 ^ v66
  let v88 = v87 & v67
  let v89 = v87 & v47
  let v90 = v76 ^ v71
  let v91 = v84 & v90
  let v92 = v91 ^ v71
  let v93 = v83 ^ v92
  let v94 = v71 & v93
  let v95 = v83 ^ v94
  let v96 = v87 & v95
  let v97 = v85 ^ v96
  let v98 = v87 ^ v97
  let v99 = v98 & v57
  let v100 = v99 ^ v89
  let v101 = v98 & v37
  let v102 = v97 & v72
  let v103 = v97 & v61
  let v104 = v99 ^ v103
  let v105 = v76 ^ v92
  let v106 = v94 ^ v105
  let v107 = v97 ^ v106
  let v108 = v107 & v50
  let v109 = v107 & v48
  let v110 = v92 ^ v106
  let v111 = v110 & v40
  let v112 = v110 & v38
  let v113 = v106 & v77
  let v114 = v106 & v42
  let v115 = v114 ^ v111
  let v116 = v104 ^ v115
  let v117 = v92 & v62
  let v118 = v87 ^ v92
  let v119 = v118 ^ v107
  let v120 = v119 & v51
  let v121 = v120 ^ v104
  let v122 = v119 & v36
  let v123 = v118 & v45
  let v124 = v123 ^ v121
  let v125 = v118 & v44
  let v126 = v125 ^ v124
  let v127 = v125 ^ v122
  let v128 = v113 ^ v127
  let v129 = v128 ^ v117
  let v130 = v112 ^ v128
  let v131 = v130 ^ v124
  let v132 = v130 ^ v116
  let v133 = v132 ^ v124
  let v134 = v102 ^ v127
  let v135 = v92 & s0
  let v136 = v111 ^ v135
  let v137 = v101 ^ v136
  let v138 = v108 ^ v137
  let v139 = v121 ^ v138
  let v140 = v88 ^ v139
  let v141 = v129 ^ v140
  let v142 = v140 ^ v126
  let v143 = v142 ^ v109
  let v144 = v136 ^ v100
  let v145 = v134 ^ v144
  let v146 = v139 ^ v145
  let v147 = v101 ^ v145
  let v148 = v144 ^ v132
  a.unsafe_set(off + 0, v147)
  a.unsafe_set(off + 1, v146)
  a.unsafe_set(off + 2, v141)
  a.unsafe_set(off + 3, v148)
  a.unsafe_set(off + 4, v132)
  a.unsafe_set(off + 5, v143)
  a.unsafe_set(off + 6, v133)
  a.unsafe_set(off + 7, v131)
}

///|
/// Applies the four deferred S-box NOTs to u16 words `0, 1, 5, 6` at `off`.
fn ks_sub_bytes_nots(a : FixedArray[UInt32], off : Int32) -> Unit {
  let s0 = a.unsafe_get(off + 0)
  let s1 = a.unsafe_get(off + 1)
  let s5 = a.unsafe_get(off + 5)
  let s6 = a.unsafe_get(off + 6)
  a.unsafe_set(off + 0, s0.lnot() & 0xFFFFU)
  a.unsafe_set(off + 1, s1.lnot() & 0xFFFFU)
  a.unsafe_set(off + 5, s5.lnot() & 0xFFFFU)
  a.unsafe_set(off + 6, s6.lnot() & 0xFFFFU)
}

///|
/// Applies upstream `inv_shift_rows_1` (`shift_rows_3`) on eight u16 words at `off`.
fn ks_inv_shift_rows_1(a : FixedArray[UInt32], off : Int32) -> Unit {
  let s0 = a.unsafe_get(off + 0)
  let s1 = a.unsafe_get(off + 1)
  let s2 = a.unsafe_get(off + 2)
  let s3 = a.unsafe_get(off + 3)
  let s4 = a.unsafe_get(off + 4)
  let s5 = a.unsafe_get(off + 5)
  let s6 = a.unsafe_get(off + 6)
  let s7 = a.unsafe_get(off + 7)
  let v149 = (s0 ^ (s0 >> 2)) & 0x00001320U
  let v150 = s0 ^ v149 ^ (v149 << 2)
  let v151 = (v150 ^ (v150 >> 1)) & 0x00005050U
  let v152 = v150 ^ v151 ^ (v151 << 1)
  let v153 = (s1 ^ (s1 >> 2)) & 0x00001320U
  let v154 = s1 ^ v153 ^ (v153 << 2)
  let v155 = (v154 ^ (v154 >> 1)) & 0x00005050U
  let v156 = v154 ^ v155 ^ (v155 << 1)
  let v157 = (s2 ^ (s2 >> 2)) & 0x00001320U
  let v158 = s2 ^ v157 ^ (v157 << 2)
  let v159 = (v158 ^ (v158 >> 1)) & 0x00005050U
  let v160 = v158 ^ v159 ^ (v159 << 1)
  let v161 = (s3 ^ (s3 >> 2)) & 0x00001320U
  let v162 = s3 ^ v161 ^ (v161 << 2)
  let v163 = (v162 ^ (v162 >> 1)) & 0x00005050U
  let v164 = v162 ^ v163 ^ (v163 << 1)
  let v165 = (s4 ^ (s4 >> 2)) & 0x00001320U
  let v166 = s4 ^ v165 ^ (v165 << 2)
  let v167 = (v166 ^ (v166 >> 1)) & 0x00005050U
  let v168 = v166 ^ v167 ^ (v167 << 1)
  let v169 = (s5 ^ (s5 >> 2)) & 0x00001320U
  let v170 = s5 ^ v169 ^ (v169 << 2)
  let v171 = (v170 ^ (v170 >> 1)) & 0x00005050U
  let v172 = v170 ^ v171 ^ (v171 << 1)
  let v173 = (s6 ^ (s6 >> 2)) & 0x00001320U
  let v174 = s6 ^ v173 ^ (v173 << 2)
  let v175 = (v174 ^ (v174 >> 1)) & 0x00005050U
  let v176 = v174 ^ v175 ^ (v175 << 1)
  let v177 = (s7 ^ (s7 >> 2)) & 0x00001320U
  let v178 = s7 ^ v177 ^ (v177 << 2)
  let v179 = (v178 ^ (v178 >> 1)) & 0x00005050U
  let v180 = v178 ^ v179 ^ (v179 << 1)
  a.unsafe_set(off + 0, v152)
  a.unsafe_set(off + 1, v156)
  a.unsafe_set(off + 2, v160)
  a.unsafe_set(off + 3, v164)
  a.unsafe_set(off + 4, v168)
  a.unsafe_set(off + 5, v172)
  a.unsafe_set(off + 6, v176)
  a.unsafe_set(off + 7, v180)
}

///|
/// Applies upstream `inv_shift_rows_2` (`shift_rows_2`) on eight u16 words at `off`.
fn ks_inv_shift_rows_2(a : FixedArray[UInt32], off : Int32) -> Unit {
  let s0 = a.unsafe_get(off + 0)
  let s1 = a.unsafe_get(off + 1)
  let s2 = a.unsafe_get(off + 2)
  let s3 = a.unsafe_get(off + 3)
  let s4 = a.unsafe_get(off + 4)
  let s5 = a.unsafe_get(off + 5)
  let s6 = a.unsafe_get(off + 6)
  let s7 = a.unsafe_get(off + 7)
  let v181 = (s0 ^ (s0 >> 2)) & 0x00003030U
  let v182 = s0 ^ v181 ^ (v181 << 2)
  let v183 = (s1 ^ (s1 >> 2)) & 0x00003030U
  let v184 = s1 ^ v183 ^ (v183 << 2)
  let v185 = (s2 ^ (s2 >> 2)) & 0x00003030U
  let v186 = s2 ^ v185 ^ (v185 << 2)
  let v187 = (s3 ^ (s3 >> 2)) & 0x00003030U
  let v188 = s3 ^ v187 ^ (v187 << 2)
  let v189 = (s4 ^ (s4 >> 2)) & 0x00003030U
  let v190 = s4 ^ v189 ^ (v189 << 2)
  let v191 = (s5 ^ (s5 >> 2)) & 0x00003030U
  let v192 = s5 ^ v191 ^ (v191 << 2)
  let v193 = (s6 ^ (s6 >> 2)) & 0x00003030U
  let v194 = s6 ^ v193 ^ (v193 << 2)
  let v195 = (s7 ^ (s7 >> 2)) & 0x00003030U
  let v196 = s7 ^ v195 ^ (v195 << 2)
  a.unsafe_set(off + 0, v182)
  a.unsafe_set(off + 1, v184)
  a.unsafe_set(off + 2, v186)
  a.unsafe_set(off + 3, v188)
  a.unsafe_set(off + 4, v190)
  a.unsafe_set(off + 5, v192)
  a.unsafe_set(off + 6, v194)
  a.unsafe_set(off + 7, v196)
}

///|
/// Applies upstream `inv_shift_rows_3` (`shift_rows_1`) on eight u16 words at `off`.
fn ks_inv_shift_rows_3(a : FixedArray[UInt32], off : Int32) -> Unit {
  let s0 = a.unsafe_get(off + 0)
  let s1 = a.unsafe_get(off + 1)
  let s2 = a.unsafe_get(off + 2)
  let s3 = a.unsafe_get(off + 3)
  let s4 = a.unsafe_get(off + 4)
  let s5 = a.unsafe_get(off + 5)
  let s6 = a.unsafe_get(off + 6)
  let s7 = a.unsafe_get(off + 7)
  let v197 = (s0 ^ (s0 >> 2)) & 0x00002310U
  let v198 = s0 ^ v197 ^ (v197 << 2)
  let v199 = (v198 ^ (v198 >> 1)) & 0x00005050U
  let v200 = v198 ^ v199 ^ (v199 << 1)
  let v201 = (s1 ^ (s1 >> 2)) & 0x00002310U
  let v202 = s1 ^ v201 ^ (v201 << 2)
  let v203 = (v202 ^ (v202 >> 1)) & 0x00005050U
  let v204 = v202 ^ v203 ^ (v203 << 1)
  let v205 = (s2 ^ (s2 >> 2)) & 0x00002310U
  let v206 = s2 ^ v205 ^ (v205 << 2)
  let v207 = (v206 ^ (v206 >> 1)) & 0x00005050U
  let v208 = v206 ^ v207 ^ (v207 << 1)
  let v209 = (s3 ^ (s3 >> 2)) & 0x00002310U
  let v210 = s3 ^ v209 ^ (v209 << 2)
  let v211 = (v210 ^ (v210 >> 1)) & 0x00005050U
  let v212 = v210 ^ v211 ^ (v211 << 1)
  let v213 = (s4 ^ (s4 >> 2)) & 0x00002310U
  let v214 = s4 ^ v213 ^ (v213 << 2)
  let v215 = (v214 ^ (v214 >> 1)) & 0x00005050U
  let v216 = v214 ^ v215 ^ (v215 << 1)
  let v217 = (s5 ^ (s5 >> 2)) & 0x00002310U
  let v218 = s5 ^ v217 ^ (v217 << 2)
  let v219 = (v218 ^ (v218 >> 1)) & 0x00005050U
  let v220 = v218 ^ v219 ^ (v219 << 1)
  let v221 = (s6 ^ (s6 >> 2)) & 0x00002310U
  let v222 = s6 ^ v221 ^ (v221 << 2)
  let v223 = (v222 ^ (v222 >> 1)) & 0x00005050U
  let v224 = v222 ^ v223 ^ (v223 << 1)
  let v225 = (s7 ^ (s7 >> 2)) & 0x00002310U
  let v226 = s7 ^ v225 ^ (v225 << 2)
  let v227 = (v226 ^ (v226 >> 1)) & 0x00005050U
  let v228 = v226 ^ v227 ^ (v227 << 1)
  a.unsafe_set(off + 0, v200)
  a.unsafe_set(off + 1, v204)
  a.unsafe_set(off + 2, v208)
  a.unsafe_set(off + 3, v212)
  a.unsafe_set(off + 4, v216)
  a.unsafe_set(off + 5, v220)
  a.unsafe_set(off + 6, v224)
  a.unsafe_set(off + 7, v228)
}

///|
/// Adds the fixsliced round constant bit into row `bit` of eight u16 words at `off`.
fn ks_add_rc(a : FixedArray[UInt32], off : Int32, bit : Int32) -> Unit {
  let mask = 0x00000080U
  a.unsafe_set(off + bit, a.unsafe_get(off + bit) ^ mask)
}

///|
/// Copies eight u16 round-key words from `src` to `src + 8` (upstream `memshift32`).
fn ks_memshift32(a : FixedArray[UInt32], src : Int32) -> Unit {
  for i in 0..<8 {
    a.unsafe_set(src + 8 + i, a.unsafe_get(src + i))
  }
}

///|
/// Implements upstream fixslice `xor_columns` on u16 round-key words.
/// Every intermediate stays below `65536` and each lane update writes one u16 word.
fn ks_xor_columns(
  a : FixedArray[UInt32],
  offset : Int32,
  idx_xor : Int32,
  idx_ror : Int32,
) -> Unit {
  for i in 0..<8 {
    let off_i = offset + i
    let prev = a.unsafe_get(off_i - idx_xor)
    let cur = a.unsafe_get(off_i)
    let rot = ((cur >> idx_ror) | (cur << (16 - idx_ror))) & 0xFFFFU
    let rk = prev ^ (0x00001111U & rot)
    let v = rk ^
      (0x0000EEEEU & (rk << 1)) ^
      (0x0000CCCCU & (rk << 2)) ^
      (0x00008888U & (rk << 3))
    a.unsafe_set(off_i, v & 0xFFFFU)
  }
}

///|
/// Derives AES-192 round keys into `rkeys` (`104` u16 words) following upstream `aes192.rs`.
fn key_schedule_192_u16(
  key : FixedArray[Byte],
  rkeys : FixedArray[UInt32],
) -> Unit {
  let first = bitslice_key_u16(key, 0)
  let second = bitslice_key_u16(key, 8)
  for i in 0..<8 {
    rkeys.unsafe_set(i, first.unsafe_get(i))
  }
  let tmp = FixedArray::make(8, 0U)
  for i in 0..<8 {
    tmp.unsafe_set(i, second.unsafe_get(i))
  }
  let mut rcon = 0
  let mut rk_off = 8
  while true {
    for i in 0..<8 {
      let v = (0x00003333U & (tmp.unsafe_get(i) >> 2)) |
        (0x0000CCCCU & (rkeys.unsafe_get(rk_off - 8 + i) << 2))
      rkeys.unsafe_set(rk_off + i, v & 0xFFFFU)
    }
    ks_sub_bytes(tmp, 0)
    ks_sub_bytes_nots(tmp, 0)
    ks_add_rc(tmp, 0, rcon)
    rcon += 1
    for i in 0..<8 {
      let mut ti = rkeys.unsafe_get(rk_off + i)
      ti = ti ^
        (
          0x00004444U &
          (((tmp.unsafe_get(i) >> 5) | (tmp.unsafe_get(i) << 11)) & 0xFFFFU)
        )
      ti = ti ^ (0x00008888U & (ti << 1))
      tmp.unsafe_set(i, ti & 0xFFFFU)
    }
    for i in 0..<8 {
      rkeys.unsafe_set(rk_off + i, tmp.unsafe_get(i))
    }
    rk_off += 8
    for i in 0..<8 {
      let ui = tmp.unsafe_get(i)
      let mut ti = (0x00003333U & (rkeys.unsafe_get(rk_off - 16 + i) >> 2)) |
        (0x0000CCCCU & (ui << 2))
      ti = ti ^ (0x00001111U & (ui >> 3))
      let t2 = ti ^
        (0x0000EEEEU & (ti << 1)) ^
        (0x0000CCCCU & (ti << 2)) ^
        (0x00008888U & (ti << 3))
      tmp.unsafe_set(i, t2 & 0xFFFFU)
    }
    for i in 0..<8 {
      rkeys.unsafe_set(rk_off + i, tmp.unsafe_get(i))
    }
    rk_off += 8
    ks_sub_bytes(tmp, 0)
    ks_sub_bytes_nots(tmp, 0)
    ks_add_rc(tmp, 0, rcon)
    rcon += 1
    for i in 0..<8 {
      let mut ti = (0x00003333U & (rkeys.unsafe_get(rk_off - 16 + i) >> 2)) |
        (0x0000CCCCU & (rkeys.unsafe_get(rk_off - 8 + i) << 2))
      let xr = ((tmp.unsafe_get(i) >> 7) | (tmp.unsafe_get(i) << 9)) & 0xFFFFU
      ti = ti ^ (0x00001111U & xr)
      let t2 = ti ^
        (0x0000EEEEU & (ti << 1)) ^
        (0x0000CCCCU & (ti << 2)) ^
        (0x00008888U & (ti << 3))
      rkeys.unsafe_set(rk_off + i, t2 & 0xFFFFU)
    }
    rk_off += 8
    if rcon >= 8 {
      break
    }
    for i in 0..<8 {
      let ui = rkeys.unsafe_get(rk_off - 8 + i)
      let mut ti = rkeys.unsafe_get(rk_off - 16 + i) ^ (0x00004444U & (ui >> 1))
      ti = ti ^ (0x00008888U & (ti << 1))
      tmp.unsafe_set(i, ti & 0xFFFFU)
    }
  }
  for g in 0..<3 {
    let i = g * 32
    ks_inv_shift_rows_1(rkeys, i + 8)
    ks_inv_shift_rows_2(rkeys, i + 16)
    ks_inv_shift_rows_3(rkeys, i + 24)
  }
  for r in 1..<13 {
    ks_sub_bytes_nots(rkeys, r * 8)
  }
}

///|
/// Expands an AES-128/192/256 key (`16`, `24`, or `32` bytes in `kb`) into the
/// non-compact fixsliced u16 round-key schedule (`88`, `104`, or `120` words).
/// Matches upstream `aes128.rs`/`aes192.rs`/`aes256.rs` `key_schedule` with `MinWord = u16`.
fn key_schedule_u16(kb : FixedArray[Byte]) -> FixedArray[UInt32] {
  match kb.length() {
    16 => {
      let rkeys = FixedArray::make(88, 0U)
      let first = bitslice_key_u16(kb, 0)
      for i in 0..<8 {
        rkeys.unsafe_set(i, first.unsafe_get(i))
      }
      let mut rk_off = 0
      for rcon in 0..<10 {
        ks_memshift32(rkeys, rk_off)
        rk_off += 8
        ks_sub_bytes(rkeys, rk_off)
        ks_sub_bytes_nots(rkeys, rk_off)
        if rcon < 8 {
          ks_add_rc(rkeys, rk_off, rcon)
        } else {
          ks_add_rc(rkeys, rk_off, rcon - 8)
          ks_add_rc(rkeys, rk_off, rcon - 7)
          ks_add_rc(rkeys, rk_off, rcon - 5)
          ks_add_rc(rkeys, rk_off, rcon - 4)
        }
        ks_xor_columns(rkeys, rk_off, 8, 7)
      }
      for g in 0..<2 {
        let i = 8 + g * 32
        ks_inv_shift_rows_1(rkeys, i)
        ks_inv_shift_rows_2(rkeys, i + 8)
        ks_inv_shift_rows_3(rkeys, i + 16)
      }
      ks_inv_shift_rows_1(rkeys, 72)
      for r in 1..<11 {
        ks_sub_bytes_nots(rkeys, r * 8)
      }
      rkeys
    }
    24 => {
      let rkeys = FixedArray::make(104, 0U)
      key_schedule_192_u16(kb, rkeys)
      rkeys
    }
    _ => {
      let rkeys = FixedArray::make(120, 0U)
      let first = bitslice_key_u16(kb, 0)
      let second = bitslice_key_u16(kb, 16)
      for i in 0..<8 {
        rkeys.unsafe_set(i, first.unsafe_get(i))
        rkeys.unsafe_set(8 + i, second.unsafe_get(i))
      }
      let mut rk_off = 8
      let mut rcon = 0
      while true {
        ks_memshift32(rkeys, rk_off)
        rk_off += 8
        ks_sub_bytes(rkeys, rk_off)
        ks_sub_bytes_nots(rkeys, rk_off)
        ks_add_rc(rkeys, rk_off, rcon)
        ks_xor_columns(rkeys, rk_off, 16, 7)
        rcon += 1
        if rcon == 7 {
          break
        }
        ks_memshift32(rkeys, rk_off)
        rk_off += 8
        ks_sub_bytes(rkeys, rk_off)
        ks_sub_bytes_nots(rkeys, rk_off)
        ks_xor_columns(rkeys, rk_off, 16, 3)
      }
      for g in 0..<3 {
        let i = 8 + g * 32
        ks_inv_shift_rows_1(rkeys, i)
        ks_inv_shift_rows_2(rkeys, i + 8)
        ks_inv_shift_rows_3(rkeys, i + 16)
      }
      ks_inv_shift_rows_1(rkeys, 104)
      for r in 1..<15 {
        ks_sub_bytes_nots(rkeys, r * 8)
      }
      rkeys
    }
  }
}

///|
/// Expands each bit of a 16-bit u16 plane word to two adjacent bits (upstream `double_bits_16_to_32`).
#inline
fn double_bits_16_to_32(b : UInt32) -> UInt32 {
  let x = b & 0xFFFFU
  let x1 = (x | (x << 8)) & 0x00FF00FFU
  let x2 = (x1 | (x1 << 4)) & 0x0F0F0F0FU
  let x3 = (x2 | (x2 << 2)) & 0x33333333U
  let x4 = (x3 | (x3 << 1)) & 0x55555555U
  x4 | (x4 << 1)
}

///|
/// Builds the u32 `Word` (`Blocks = U2`) round-key broadcast schedule from u16 round keys.
fn broadcast_rk32(rk16 : FixedArray[UInt32]) -> FixedArray[UInt32] {
  let out = FixedArray::make(rk16.length(), 0U)
  for i in 0..<rk16.length() {
    out.unsafe_set(i, double_bits_16_to_32(rk16.unsafe_get(i)))
  }
  out
}

///|
/// Expands each bit of a 16-bit round-key word to four adjacent bits (upstream `quad_bits_16_to_64`).
fn quad_bits_16_to_64(b : UInt32) -> UInt64 {
  let x = b.to_uint64() & 0xFFFFUL
  let x1 = (x | (x << 24)) & 0x000000FF000000FFUL
  let x2 = (x1 | (x1 << 12)) & 0x000F000F000F000FUL
  let x3 = (x2 | (x2 << 6)) & 0x0303030303030303UL
  let x4 = (x3 | (x3 << 3)) & 0x1111111111111111UL
  x4 | (x4 << 1) | (x4 << 2) | (x4 << 3)
}

///|
/// Builds the u64 `Word` round-key words from u16 round keys (upstream `Word::broadcast` for u64).
/// Used by the `V128` `i64x2` kernel where each 64-bit lane holds the same 4-block round key word.
fn broadcast_rk64(rk16 : FixedArray[UInt32]) -> FixedArray[UInt64] {
  let out = FixedArray::make(rk16.length(), 0UL)
  for i in 0..<rk16.length() {
    out.unsafe_set(i, quad_bits_16_to_64(rk16.unsafe_get(i)))
  }
  out
}
