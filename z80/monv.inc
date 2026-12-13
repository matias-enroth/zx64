; ---------------------------------------------------------------- V
; V: the ZX81's essential system variables, read-only (": 4004 00 80"
; changes one): its program's layout, then its running state, three a
; line, read as M reads them; each line a "#" one, to read, not to run.
; vtab: ASCII as it is shown; a byte $80 + n, the word at $4000 + n in
; hex; 0 the line's end, another 0 the last. In part 1 on zx64, in
; part 3 on the C128 builds (mon.asm).
cmd_v:  ld hl,vtab
cv_ln:  call lstart
cv_c:   ld a,(hl)
        inc hl
        or a
        jr z,cv_e
        jp m,cv_w
        if MON128 != 1          ; (zx64, zx128vic: the C64's and the C128's
        cp '_'                  ; character ROMs have no "_", their $1F is a
        jr nz,cv_p              ; left arrow: their $64, a line along the
        ld a,$64                ; bottom, instead. zx128's VDC font has "_"
        call pscr               ; at $1F)
        jr cv_c
cv_p:
        endif
        call pch
        jr cv_c
cv_w:   push hl
        and $7F
        ld l,a
        ld h,$40
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call phex4
        pop hl
        jr cv_c
cv_e:   call down
        ld a,(hl)
        or a
        jr nz,cv_ln
        ret
vtab:   db "#D_FILE ",$8C,"  DF_CC  ",$8E,"  VARS   ",$90,0     ; $400C $400E $4010
        db "#E_LINE ",$94,"  STKEND ",$9C,"  RAMTOP ",$84,0     ; $4014 $401C $4004
        db "#PPC    ",$87,"  FRAMES ",$B4,0                     ; $4007 $4034
        db 0
