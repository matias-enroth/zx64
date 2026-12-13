; joyteach.inc - F3: the stick's layout on the top row (joynext, joyshow),
; and hold F3: teaching it one (teach), with tkeys and keyc. Part of
; kbd.inc, which includes it where it was unless COLDHI is set (hw64.inc):
; zx64 has it in its second area (z80/zx64.asm), in blocks of one run
; each (hfit; nothing on the C128s): teach with tc_dn's part in one, as
; their JRs need, tc_out's in reach after it. kbd.inc's header lists what
; it needs.

        hfit 62
; F3: the other layout, 5678+0 or the taught one if there is one, shown
; on the top row by its keys.
joynext:
        ld a,(joyhave)
        or a
        jr z,jn_set             ; none taught: 5678+0 (A = 0)
        ld a,(joyidx)
        xor 1
jn_set: ld (joyidx),a
joyshow:
        call joylay
        call jcomp
jshow:  ld hl,JMSG
        jp showb
jcomp:  push hl                 ; HL: a layout. JMSG: msg_joy with its keys
        ld hl,msg_joy
        ld de,JMSG
        call msgx
        pop hl
        ld de,JMSG+12
        ld b,5
js_key: push bc
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        push de
        call keyc
        pop de
        ld (de),a
        inc de
        inc de
        inc de
        pop hl
        pop bc
        djnz js_key
        ret

        hfit 170
; Hold F3 (from mon_go, interrupts off, the program frozen): the top row
; asks for each of the stick's keys in turn, the layout so far with a ? at
; the one asked. The first key down other than SHIFT is the answer (a C64
; cursor key: its key without SHIFT), or SHIFT alone; F1: none; F5: give
; up, the layout as before F3. Taken once all keys are up again.
teach:  ld a,1
        ld (teaching),a
        ld hl,JTEACH            ; all none to start with
        ld b,5
tc_clr: ld (hl),$FE
        inc hl
        ld (hl),$FF
        inc hl
        djnz tc_clr
        ld de,JTEACH            ; DE: the key asked for
tc_ask: push de
        ld hl,JTEACH
        call jcomp
        pop de
        ld a,e                  ; the ? at JMSG + 12 + 3 * its number
        sub JTEACH&$FF
        ld l,a
        rra
        add a,l
        add a,(JMSG&$FF)+12
        ld l,a
        ld h,JMSG/256
        ld (hl),$8F             ; an inverse ?
        push de
        call jshow
        pop de
        ld b,0                  ; B: 0 nothing yet, 1 SHIFT, 2 a key
tc_up:  call tkeys
        jr nz,tc_up             ; all keys up first
tc_wait:
        call tkeys
        jr nz,tc_dn
        ld a,b                  ; all up again: answered?
        or a
        jr z,tc_wait
        inc de
        inc de
        ld a,e
        cp (JTEACH+10)&$FF
        jr nz,tc_ask
        ld hl,JTEACH            ; all five: the custom layout
        ld de,joycus
        ld bc,10
        ldir
        ld a,1
        ld (joyidx),a
        ld (joyhave),a
        jr tc_end
tc_dn:  ld a,(cmat)
        bit 6,a
        jr z,tc_out             ; F5
        ld l,$FE
        bit 4,a
        ld a,$FF                ; F1: none
        jr z,tc_two
        ld a,b
        cp 2
        jr z,tc_wait            ; answered already
        ld h,KPAGE/256          ; the first row with a key down
        ld c,8
tc_row: ld a,(hl)
        bit 0,l
        jr nz,tc_r1
        or 1                    ; (SHIFT doesn't count here)
tc_r1:  or $E0
        inc a
        jr nz,tc_key
        rlc l
        dec c
        jr nz,tc_row
        ld a,b                  ; none: SHIFT alone?
        or a
        jr nz,tc_wait
        ld a,(KPAGE+$FE)
        rra
        jr c,tc_wait
        ld l,$FE
        ld a,l
        ld b,1
        jr tc_put
tc_key: dec a                   ; the row: its lowest key
        ld c,$FE
tc_bit: rra
        jr nc,tc_m
        rlc c
        jr tc_bit
tc_m:   ld a,c
tc_two: ld b,2
tc_put: ex de,hl
        ld (hl),e
        inc hl
        ld (hl),a
        dec hl
        ex de,hl
        jr tc_wait
        hfit 24
tc_out: ld a,(f3old)
        ld (joyidx),a
tc_end: call tkeys
        jr nz,tc_end            ; until every key is up
        xor a
        ld (teaching),a
        ld (f3on),a
        call mirror             ; the IN A,($FE) copies all up too
        jp joyshow

        hfit 24
; The next frame (the raster flag, polled: interrupts are off), then the
; keys: scan's Z if none is down. Keeps B, DE.
tkeys:  vic_rd $19
        rra
        jr nc,tkeys
        call notbad             ; (see notbad)
        jr c,tkeys
        ld a,1
        vic_wr $19
        push bc
        push de
        call scan
        pop de
        pop bc
        ret


        hfit 27
; A = a row select, C = an AND mask: the key's character (keychr).
keyc:   ld hl,keychr-5
        ld de,5
kc_row: add hl,de               ; 5 a row: down to the row's 0 bit
        rrca
        jr c,kc_row
        ld a,c
        inc a
        ld a,c
        jr nz,kc_bit
        ld a,(keychr+40)        ; mask $FF: none
        ret
kc_bit: rrca                    ; then along to the key's 0 bit
        jr nc,kc_got
        inc hl
        jr kc_bit
kc_got: ld a,(hl)
        ret
