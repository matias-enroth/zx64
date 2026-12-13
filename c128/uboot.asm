; zx128 - the disk's boot sector and its loader: ZX128 (ZX128VIC) through
; an Ultimate's DOS, or the kernal's LOAD as before.
;
; This is track 1 from sector 0 as tools/build.py writes it (uboot()): the
; C128's kernal reads sector 0 to $0B00, then its four extra blocks
; (sectors 1-4) to $0C00-$0FFF in bank 0, and calls the sector's code
; (sect). No file name in the sector, so the kernal loads nothing itself.
; sect sums the extra blocks first (BSUM, from build.py): a block not as
; written (a read error, or a SAVE there after a VALIDATE freed it) and
; it loads ZX128 the kernal's way, as the sector alone always did.
;
; With an Ultimate's Command Interface on ($DF1C-$DF1F), ZX128 comes from
; zx128.d64 (zx128vic.d64) in a zx64 folder at the top of a USB stick or
; the SD card (/USB0/zx64/zx128.d64 ...), read through the Ultimate's DOS,
; not the drive: with its REU on, the DOS loads the file into the REU
; and one fetch puts it in place; without, a byte at a time. As on the
; C64 (c64/stub.asm, where these routines come from): the file counts
; only if its length, sum and load address are this build's (ULEN, USUM,
; ULA from build.py), so another build's disk there, or none, and the
; kernal loads it from the drive, as it always has. Then JMP $1300
; (boot128's entry), with $BA still the drive the boot sector came from.
;
; Bank 0 throughout: $FF00 = $3E (RAM, I/O in) while the DOS works, and
; $D506's bit 6 clear, so the REU fetches into bank 0 (zx64-notes:
; zx128-hw-spike.md, "REU and the Z80"). Interrupts off meanwhile: the
; kernal's IRQ wants its own $FF00.

!cpu 6502

SETBNK  = $ff68
SETNAM  = $ffbd
SETLFS  = $ffba
READST  = $ffb7
LOAD    = $ffd5
CR      = $ff00
RCR     = $d506
PTR     = $fb                   ; (the kernal leaves $FA-$FE to the user)
UPTR    = $fd                   ; what usend sends
UCTL    = $df1c                 ; the Ultimate's Command Interface: control
UCMD    = $df1d                 ; (write) and state (read); a command's
UDATA   = $df1e                 ; bytes, and $C9 when read; the reply's
USTAT   = $df1f                 ; data, and its status
START   = $1300                 ; boot128's entry

!ifndef ULEN { ULEN = 0 }       ; this build's ZX128: length, 16-bit sum
!ifndef USUM { USUM = 0 }       ; (load address included), load address,
!ifndef ULA { ULA = START }     ; from build.py
!ifndef VIC { VIC = 0 }         ; 1: zx128vic's disk and file
!ifndef BSUM { BSUM = 0 }       ; the extra blocks' 16-bit sum (build.py)

* = $0b00                       ; ---- sector 0
        !text "CBM"
        !word uboot             ; the extra blocks: where, bank 0, how many
        !byte 0, (uend0 - uboot + 255) / 256
!if VIC {                       ; "BOOTING ZX128..."
        !text "ZX128VIC", 0
} else {
        !text "ZX128", 0
}
        !byte 0                 ; no file: the kernal loads nothing
sect:   cld                     ; (the kernal's JSRFAR: P from $05)
        lda #>uboot             ; the extra blocks as build.py wrote them?
        sta PTR+1
        ldy #0
        sty PTR
        tya
        tax
-       clc
        adc (PTR),y
        bcc +
        inx
+       iny
        bne -
        inc PTR+1
        ldy PTR+1
        cpy #>ublkend
        ldy #0
        bcc -
        cmp #<BSUM
        bne kload
        cpx #>BSUM
        bne kload
        jsr uboot               ; back only if ZX128 didn't come that way

; The kernal's LOAD "ZX128",dev,1 into bank 0, as the boot sector's file
; name had it.
kload:  lda #0
        tax
        jsr SETBNK
        lda #fnamee-fname
        ldx #<fname
        ldy #>fname
        jsr SETNAM
        lda #1
        ldx $ba
        bne +
        ldx #8
+       ldy #1
        jsr SETLFS
        lda #0
        jsr LOAD
        bcs +
        jsr READST              ; a read error with the carry clear: not
        and #$bf                ; all of it there (bit 6: the end, fine)
        bne +
        jmp START
+       rts                     ; (the kernal's boot: back to BASIC)

fname:
!if VIC {
        !pet "zx128vic"
} else {
        !pet "zx128"
}
fnamee:
        !fill $0c00 - *, 0

; ---- the extra blocks: ZX128 through the Ultimate's DOS, then JMP
; START; else back to sect, $FF00 and $D506 as they were, interrupts on
; (as the kernal's boot has them).
uboot:  sei
        lda CR
        sta cr0
        lda #$3e                ; bank 0, all RAM, I/O on
        sta CR
        lda RCR                 ; the REU's DMA into bank 0
        sta rcr0
        and #$3f
        sta RCR
        jsr ufind
        lda ufound
        beq +
        jsr uload
        bcs +
        lda rcr0
        sta RCR
        jmp START               ; (boot128 sets $FF00 and $D506 itself)
+       lda rcr0
        sta RCR
        lda cr0
        sta CR
        cli
        rts

; ---- the Ultimate's DOS (its Command Interface, target 1)
; ufound := 1 if the Command Interface answers and one of the places has
; the d64: its DOS then stands in it. ureu := 1 if an REU answers.
ufind:  ldx #4                  ; $C9, four times (not an open bus by chance)
-       lda UCMD
        cmp #$c9
        beq +
        rts
+       dex
        bne -
        lda #$04                ; abort whatever was going on
        sta UCTL
        ldx #0                  ; and wait till it's handled: idle, not
        ldy #0                  ; busy (up to ~0.8 s, then no Ultimate)
-       lda UCTL
        and #$34
        beq +
        dex
        bne -
        dey
        bne -
        rts
+       lda #$08                ; clear an error
        sta UCTL
-       lda #<ucd               ; CHANGE_DIR /ROOT/zx64/zx128.d64
        ldx #>ucd
        ldy #ucde-ucd
        jsr usend
        ldx uroot
        lda uroots,x            ; the root: its length, then its name
        tay
        txa
        sec
        adc #<uroots
        ldx #>uroots
        bcc +                   ; (the table may cross a page)
        inx
+       jsr usend
        lda #<udir
        ldx #>udir
        ldy #udire-udir
        jsr usend
        jsr ucmd
        bcc +
        ldx uroot               ; not there: the next place
        lda uroots,x
        sec
        adc uroot
        sta uroot
        cmp #urootse-uroots
        bcc -
        rts
+       inc ufound
        ldx #$55                ; an REU? (its registers keep what they get;
        stx $df02               ; nothing there doesn't)
        ldy #$aa
        sty $df03
        cpx $df02
        bne +
        cpy $df03
        bne +
        inc ureu
+       rts

; ZX128 from the Ultimate's DOS. C=0 if it is this build's (its length,
; sum and load address), C=1 if not, or not there. A byte for a place
; outside START-$CFFF isn't stored, and the file doesn't count.
uload:  lda #<uopen             ; OPEN_FILE (read) zx128.prg
        ldx #>uopen
        ldy #uopene-uopen
        jsr usend
        jsr ucmd
        bcc +
        rts                     ; not there
+       lda #0
        sta ulen
        sta ulen+1
        sta usum
        sta usum+1
        sta ubad
        lda ureu
        beq +
        jmp ureul               ; by the REU
+       lda #<uread             ; READ_DATA, up to 64K
        ldx #>uread
        ldy #ureade-uread
        jsr usend
        lda #$01                ; push it
        sta UCTL
        jsr ubyte               ; the load address
        bcs uend
        sta PTR
        sta uaddr
        jsr ubyte
        bcs uend
        sta PTR+1
        sta uaddr+1
uloop:  jsr ubyte
        bcs uend
        ldy PTR+1               ; the places it may go
        cpy #>START
        bcc ubadp
        cpy #$d0
        bcs ubadp
        ldy #0
        sta (PTR),y
        beq unext               ; (Y = 0)
ubadp:  inc ubad
unext:  inc PTR
        bne uloop
        inc PTR+1
        bne uloop
uend:   lda #$02                ; done with the reply
        sta UCTL
        jsr uclosef
uchk:   lda ubad                ; this build's file, all of it stored?
        bne ++
        ldx #5
-       lda ulen,x              ; length, sum, load address
        cmp want,x
        bne ++
        dex
        bpl -
        clc
        rts
++      sec
        rts

; The next byte of the reply, counted and summed. C=1: no more. Data
; and state from one read of the register: a part arriving between two
; reads would pass for "none left, more to come" (accepted unread, so
; skipped) or "none left, the last" (the file cut short). "None there"
; is read twice: the Ultimate shows a new part's state a clock before
; its data.
ubyte:  jsr uwait               ; not busy, or data there
        bcs ++
        lda UCTL
        bmi +                   ; data there
        lda UCTL                ; again, microseconds later
        bmi +
        and #$30
        cmp #$30                ; a part read, more to come: on
        bne ++
        lda #$02
        sta UCTL
        bne ubyte
+       lda UDATA
        pha
        clc
        adc usum
        sta usum
        bcc +
        inc usum+1
+       inc ulen
        bne +
        inc ulen+1
+       pla
        clc
        rts
++      sec
        rts

; Y bytes from A/X (low/high) into the command being built.
usend:  sta UPTR
        stx UPTR+1
        sty ucnt
        ldy #0
-       cpy ucnt
        beq +
        lda (UPTR),y
        sta UCMD
        iny
        bne -
+       rts

; Wait while the Command Interface is busy with no data: C=0 when it
; isn't. C=1 after ~6 s of CPU time busy (its clock stops during much of
; the DOS's work, so longer by the wall): the Ultimate has gone quiet,
; and from then on every wait gives up at once (udead), so the boot
; falls back to the drive instead of hanging at BOOTING.
uwait:  lda udead
        bne +++
        ldx #0
        ldy #0
        lda #6
        sta ut
-       lda UCTL
        bmi ++
        and #$30
        cmp #$10
        bne ++
        dex
        bne -
        dey
        bne -
        dec ut
        bne -
        inc udead
+++     sec
        rts
++      clc
        rts

; Push the command built, wait for its reply: C=0 if its status is 00.
ucmd:   lda #$01
        sta UCTL
        jsr uwait
        bcc +
        rts                     ; (C=1: no reply)
+       ldy #0                  ; the reply's data: its first 7 bytes kept
-       lda UCTL
        bpl +
        lda UDATA
        cpy #7
        bcs -
        sta ubuf,y
        iny
        bne -
+       ldx #0
        stx ust
        stx ust+1
-       bit UCTL                ; the status's first two bytes
        bvc +
        lda USTAT
        cpx #2
        bcs -
        sta ust,x
        inx
        bne -
+       lda #$02                ; done with it
        sta UCTL
        lda ust
        cmp #'0'
        bne +
        lda ust+1
        cmp #'0'
        bne +
        clc
        rts
+       sec
        rts

; CLOSE_FILE.
uclosef:
        lda #<uclose
        ldx #>uclose
        ldy #uclosee-uclose
        jsr usend
        jmp ucmd

urbad:  sec                     ; not this build's (ureul)
        rts

; uload's way with the REU (the file open, ulen, usum and ubad 0): the
; DOS loads it into the REU at 0; its length (the reply says it: "$  7F0B
; BYTES LOADED TO REU ...") and load address must be this build's, so the
; fetch writes only where this build's file goes; then the fetch, and
; the sum from RAM. No REU load (an older Ultimate): the byte reader.
ureul:  lda #<ulreu             ; LOAD_REU
        ldx #>ulreu
        ldy #ulreue-ulreu
        jsr usend
        jsr ucmd
        php
        jsr uclosef
        plp
        bcc +
        lsr ureu
        jmp uload
+       ldx #1                  ; the count, hex, spaces before it
--      lda ubuf,x
        ldy #4
-       asl ulen
        rol ulen+1
        dey
        bne -
        cmp #$3a                ; C: a letter
        and #$0f
        bcc +
        adc #8                  ; (+9) A-F, a-f: 10-15
+       ora ulen
        sta ulen
        inx
        cpx #7
        bne --
        lda ulen                ; this build's length?
        cmp want
        bne urbad
        lda ulen+1
        cmp want+1
        bne urbad
        lda #<uaddr             ; the load address into uaddr
        sta $df02
        lda #>uaddr
        sta $df03
        ldx #2
        ldy #0
        lda #0
        jsr rfetch
        lda uaddr
        cmp want+4
        bne urbad
        lda uaddr+1
        cmp want+5
        bne urbad
        lda uaddr               ; the rest, from REU 2, to it
        sta $df02
        sta PTR
        lda uaddr+1
        sta $df03
        sta PTR+1
        lda ulen
        sec
        sbc #2
        sta rcnt
        tax
        lda ulen+1
        sbc #0
        sta rcnt+1
        tay
        lda #2
        jsr rfetch
        inc rcnt+1              ; (whole pages + 1: counted down to 0)
        lda uaddr               ; the sum from RAM
        clc
        adc uaddr+1
        ldx #0
        bcc +
        inx
+       ldy #0
upage:  dec rcnt+1              ; whole pages
        beq ulast
-       clc
        adc (PTR),y
        bcc +
        inx
+       iny
        bne -
        inc PTR+1
        bne upage
ulast:  cpy rcnt                ; the rest of the last
        beq +
        clc
        adc (PTR),y
        bcc ++
        inx
++      iny
        bne ulast
+       sta usum
        stx usum+1
        jmp uchk

; An REU fetch: X/Y (low/high) bytes from REU A (in its first 256) to the
; address already in $DF02/$DF03.
rfetch: sta $df04
        lda #0
        sta $df05
        sta $df06
        sta $df0a               ; both addresses count up
        stx $df07
        sty $df08
        lda #$91                ; fetch, now
        sta $df01
        rts

ucd:    !byte $01, $11, '/'
ucde:
udir:
!if VIC {
        !text "/zx64/zx128vic.d64"
} else {
        !text "/zx64/zx128.d64"
}
udire:
uroots: !byte 4
        !text "USB0"
        !byte 4
        !text "USB1"
        !byte 4
        !text "USB2"
        !byte 2
        !text "SD"
urootse:
uopen:  !byte $01, $02, $01
!if VIC {
        !text "zx128vic.prg"
} else {
        !text "zx128.prg"
}
uopene:
uread:  !byte $01, $04, $ff, $ff
ureade:
uclose: !byte $01, $03
uclosee:
ulreu:  !byte $01, $21, 0, 0, 0, 0, 0, 0, 1, 0  ; LOAD_REU to REU 0, up to 64K
ulreue:
want:   !word ULEN, USUM, ULA   ; (as ulen, usum, uaddr: compared as one)
ulen:   !word 0
usum:   !word 0
uaddr:    !word 0
ureu:   !byte 0                 ; 1: an REU answers
ufound: !byte 0
uroot:  !byte 0
ucnt:   !byte 0
ust:    !byte 0, 0
ubad:   !byte 0
rcnt:   !word 0
cr0:    !byte 0
rcr0:   !byte 0
udead:  !byte 0                 ; 1: the Ultimate stopped answering (uwait)
ut:     !byte 0
ubuf:   !fill 7, 0              ; a reply's first bytes
uend0:
        !fill (uend0 - uboot + 255) / 256 * 256 - (uend0 - uboot), 0
ublkend:                        ; (sect sums uboot to here)
!if ublkend > $1000 {
        !error "the loader runs past $0FFF (the function keys' $1000)"
}
