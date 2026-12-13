; rompatch.inc - the ROM's display and key wait, as zx64 patches them
; (tools/build.py's patches): frame (DISPLAY-1's picture), slowfast
; (SLOW/FAST), keywait (the editor's key wait), and notbad. Shared by zx64
; and zx128. The includer provides:
;
;   equates   CDFLAG DEBOUNCE LASTK KALL KALL_ROM
;   variables monreq d1active tick irqseen hello edit eframes kbuf
;             (vars.inc)
;   code      mon_call (F5), ovl_tick, show and msg_hello (the
;             version, once), frames_dec, mykbd, kq_pop, kq_flush
;             (kbd.inc), and the vic_rd/vic_wr macros
;   macro     kb_lkhold: as keywait hands the ROM a key from the type-
;             ahead queue (may change A): see irq.inc's irq_lastk
;   macro     kw_hello: at the first key wait after power on, before the
;             version is shown (may change A, F, BC, DE and HL)
;   equate    FRFLAG: the VIC register $19 as frame reads it
;   macro     fr_tickz: Z if the tick (DE) is still C's (may change A);
;             empty where vic_rd keeps the flags
;   macro     pic_poll: pic_tick (the picture's work for a frame, see
;             irq.inc) from here, where interrupts are on (frame's EI): an
;             IRQ may still come in the middle of it

; ---------------------------------------------------------------- frame
; Replaces the picture part of the ROM's DISPLAY-1 ($0277): wait for the
; next frame, then the ROM loops back to $0229 (FRAMES, keyboard).
;
; The Z80 sits here nearly all the time at the K cursor, and the cartridge
; can lose a byte: whenever the bus comes back to it (a CPU switch, the
; Ultimate's freeze or DMA), a fetch can read wrong, as a NOP or as $FF
; (RST $38: irqh, which counts it as stray and returns to the next byte).
; So the loop is written to survive any one byte lost: no JP nn or CALL
; in it (their operands jump anywhere when read wrong); the JRs' operands
; and the bytes that follow each opcode are harmless as code, and the
; JRs' read as 0 or $FF too (the VIC is read at mirrors $D099 (FRFLAG
; on zx64), $D091 and $D092: $99 is SBC A,C, $91 SUB C, $92 SUB D; tick
; by LD A,(DE), as its address is DEC HL). The worst a lost byte does is end the frame early,
; or poll the flag a round late. (So the layout matters: the JRs'
; offsets are $F6, OR n, and $DE, SBC A,n.)
;
; The round reads nothing off the stack. The Ultimate's stop loses the
; access of an M-cycle that began on a short T1 (Fable's sled rule, notes
; kblock), and one of a RET's two stack reads is always on one: the old
; round's RET NC came back to $FFxx now and then, a lock. So it goes
; round by JR and leaves by RET cc only, to fr_flag (pushed at fr_arm).
; The round is 50 T, even: its M-cycles keep their kind of T1 from round
; to round.
; Keep it so: tools/simulate.py loses each byte of it in turn.
frame:  ld a,(monreq)           ; F5 (seen by KEYBOARD): the monitor
        or a
        call nz,mon_call
        ld a,2
        ld (d1active),a
        ei
        ld de,tick              ; DE: tick, HL: fr_flag, both kept
        ld a,(de)
        ld c,a                  ; C: the frame's tick
        ld b,0                  ; B: the flag seen set, believed, in a row
        ld hl,fr_flag
fr_arm: push hl                 ; the round's way out (RET cc)
fr_wait:
        ld a,(de)
        cp c
        ret nz                  ; the IRQ has been: to fr_flag (NZ)
        vic_rd FRFLAG           ; the raster flag ($D019), which the VIC
        rra                     ; latches at line 250 even with its IRQ
        ret c                   ; masked. Set: to fr_flag (Z)
        jr fr_wait              ; ($F6, OR n, if the JR is lost: NZ, and
        ret                     ; it eats this. Read as 0: this pops the
fr_flag:                        ; fr_flag that no RET cc took)
        fr_tickz                ; (the C128: Z again, as IN set the flags)
        ret nz                  ; the IRQ has been: next frame
        vic_rd $91              ; set: believed? (notbad's rule) $D011 bit 7,
        rla                     ; the line's bit 8, into the carry
        vic_rd $92              ; $D012
        adc a,7                 ; 0-47 and 249-255 wrap below 55; 256-302
        cp 55                   ; too (303-311 wait for line 0)
        sbc a,a                 ; $FF: believed
        inc b
        and b
        ld b,a                  ; believed readings in a row, else 0
        ld a,(irqseen)          ; one is enough with no IRQ so far. /INT
        cp b                    ; has worked: the IRQ should take the flag
        jr nc,fr_arm            ; at once; still set at the next read, no
fr_poll:                        ; IRQs come (irqseen was set by a call, USR
        ei                      ; 8192, or the wire came loose): poll from
        xor a                   ; now on. (EI: on already, unless frame's
        ld (irqseen),a          ; was lost; and what a lost JR NC eats)
        dec a
        vic_wr $19              ; acknowledge
        ld a,(de)               ; count the frame, as the IRQ does
        inc a
        ld (de),a
        call ovl_tick
        pic_poll                ; (interrupts on: see pic_poll)
        ret

; The raster flag ($D019 bit 0) can read as set when it isn't, just
; after a bad line, when the VIC has had the bus: seen on hardware, the
; monitor's frame wait came back every 32 lines. A flag read while the
; raster is where there are no bad lines is believed: line 250 (where
; it is set) to the end of the frame, and the top border. Carry: not
; there, don't believe it. Keeps all but A and the flags. (frame has the
; same test inline; the bytes here are lost-byte safe too: see frame.)
notbad: vic_rd $91              ; $D011 bit 7: the line's bit 8, so 256-311
        rla
        ccf
        ret nc
        vic_rd $92              ; $D012
        add a,7                 ; 0-47 and 249-255 wrap below 55: carry
        cp 55
        ccf
        ret

; ---------------------------------------------------------------- SLOW/FAST
; Replaces ROM $0207, which starts or stops the display to suit CDFLAG
; bit 6. SLOW: interrupts on, the IRQ does the display's work. FAST: off,
; as a ZX81 takes none in FAST mode. (SET-FAST, $02E7, is patched to DI.)
slowfast:
        ld hl,CDFLAG
        res 7,(hl)
        bit 6,(hl)
        jr z,sf_fast
        ei
        ret
sf_fast:
        di
        ret

; The editor's key wait (DISPLAY-6): $04CC, CALL Z,DISPLAY-1, patched to
; call here. INPUT waits here too. Returns as DISPLAY-1 does with a key:
; LAST_K set, CDFLAG bit 0 set, HL = CDFLAG.
; frame() has the interrupts on while the ROM waits; in FAST mode they go
; off again once the key is taken, before anything runs.
; With kbuf (F1), keys come from the type-ahead queue instead of through
; the ROM's debounce (see edges).
keywait:
        push af
        ld a,(hello)            ; the first time after power on: the version
        or a                    ; on the top row
        jr z,kw_go
        xor a
        ld (hello),a
        push hl
        kw_hello
        ld hl,msg_hello
        call show
        pop hl
kw_go:  ld a,(edit)             ; back from a program: what was typed
        or a                    ; meanwhile was for it, not the editor
        call z,kq_flush
        ld a,1
        ld (edit),a
        ld a,KALL_ROM           ; the ROM's byte back, for graphics mode
        ld (KALL),a
        xor a
        ld (eframes),a
        ld a,(kbuf)
        or a
        jr nz,kw_buf
        pop af
kw_call:
        call $0229
        push af                 ; what was queued meanwhile was the ROM's key
        call kq_flush           ; too (F1 back on during its wait): or it
        pop af                  ; would come twice
kw_end: push af
        ld a,(CDFLAG)
        bit 6,a
        jr nz,kw_done
        di
kw_done:
        pop af
        ret

kw_buf: pop af
kb_loop:
        xor a                   ; as if the ROM's debounce had run down,
        ld (DEBOUNCE),a         ; for when F1 switches back to it
        call mykbd              ; a scan: new key presses into the queue
        call kq_pop
        jr nz,kb_key
        ld a,(kbuf)             ; F1 just now: the ROM's own way from here
        or a
        jr z,kw_call
        call frames_dec         ; FRAMES, as DISPLAY-1 counts it
        call frame
kw_frame:
        jr kb_loop
kb_key: kb_lkhold               ; (the IRQ's LAST_K held back a while,
        ld (LASTK),hl           ; from before this store)
        xor a
        ld (d1active),a         ; the IRQ scans again from the next frame
        ld hl,CDFLAG
        set 0,(hl)              ; a key, as DISPLAY-1 says it
        jr kw_end
