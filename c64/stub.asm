; zx64 - the boot file, ZX81: LOAD "ZX81",8 and RUN.
;
; A stub that loads the rest, ZX64 (c64/boot.asm's file: the 6510 loader,
; the patched ROM and the Z80 code), by JiffyDOS where the drive speaks it
; (c64/jcore.asm), else the kernal's way. On a JiffyDOS drive the monitor
; comes too (zx64mon, zx64mon2), so F5 needs no disk. Then it sets the
; C64 up for zx64 (the helpers and zx64's second area in place as soon
; as ZX64 is in, then the screen, the VIC, the JiffyDOS reader) and calls
; ZX64's zgo, which starts the Z80. That runs once, so it is here, not in
; ZX64's resident code.
;
; ZX64 loads over this, from $0801: the loader runs at $CA00, in the
; ZX81's RAM, which nothing uses until the ZX81 starts.
;
; On an Ultimate with its Command Interface on, the three files come from
; zx64.d64 in a zx64 folder at the top of a USB stick or the SD card
; (/USB0/zx64/zx64.d64 ...), read through the Ultimate's DOS ($DF1C-
; $DF1F), not the drive: much faster. A file read that way counts only
; if its length and sum are this build's (build.py gives them): another
; zx64's disk there, or none, and the drive gives it as above. With the
; Ultimate's REU on, its DOS loads each file into the REU and an REU
; fetch puts it in place: about ten times as fast as reading it a byte
; at a time, which stays for an Ultimate without the REU.

!cpu 6510

SETNAM  = $ffbd
SETLFS  = $ffba
OPEN    = $ffc0
CLOSE   = $ffc3
CHKIN   = $ffc6
CLRCHN  = $ffcc
CHROUT  = $ffd2
PTR     = $fb
UPTR    = $fd                   ; what usend sends
UCTL    = $df1c                 ; the Ultimate's Command Interface: control
UCMD    = $df1d                 ; (write) and state (read); a command's
UDATA   = $df1e                 ; bytes, and $C9 when read; the reply's
USTAT   = $df1f                 ; data, and its status

!ifndef ULEN0 { ULEN0 = 0 }     ; this build's files, their length and
!ifndef USUM0 { USUM0 = 0 }     ; 16-bit sum (load address included)
!ifndef ULEN1 { ULEN1 = 0 }     ; from build.py: ZX64, ZX64MON,
!ifndef USUM1 { USUM1 = 0 }     ; ZX64MON2. 0: never read that way
!ifndef ULEN2 { ULEN2 = 0 }
!ifndef USUM2 { USUM2 = 0 }
!ifndef ULA0 { ULA0 = 0 }       ; and its load address
!ifndef ULA1 { ULA1 = 0 }
!ifndef ULA2 { ULA2 = 0 }
CINT    = $ff81
IOINIT  = $ff84
RESTOR  = $ff8a
!ifndef ZGO { ZGO = 0 }         ; ZX64's labels (c64/boot.asm), from build.py:
!ifndef ZHCALL { ZHCALL = 0 }   ; the Z80's first start, the helpers' call, the NMI's
!ifndef ZNMI { ZNMI = 0 }       ; RTI, the drive's number
!ifndef ZDEV { ZDEV = 0 }
!ifndef ZUCI { ZUCI = 0 }       ; ZX64's uci: 1, zx64.d64 found
!ifndef HCHARS { HCHARS = 0 }   ; chars's number for hcall
!ifndef HPAGES { HPAGES = 1 }   ; the helpers: pages at ZX64's end ($4000)
!ifndef HILEN { HILEN = 1 }     ; zx64's second area (Z80 ZX64HI) behind
!ifndef HIDEST { HIDEST = $e800 } ; them: its length and place
!ifndef ZJINST { ZJINST = 0 }   ; ZX64's copy of the JiffyDOS reader's jinst
LOADER  = $ca00                 ; six pages, up to $CFFF: under the I/O
MONZM   = $4003                 ; zx64mon's "ZM" (C64 $4000: JP, then "ZM")
MB      = $3f00                 ; ZX64's mailbox (as c64/boot.asm's)

JCORE = $0e20                   ; the JiffyDOS reader, put in place from here
        !source "jcore.asm"

*= $0801
        !byte $0b,$08,$0a,$00,$9e,$32,$30,$36,$31,$00,$00,$00  ; 10 SYS2061

        jsr jinst
        ldx #0
-       lda ldimg,x
        sta LOADER,x
        lda ldimg+$100,x
        sta LOADER+$100,x
        lda ldimg+$200,x
        sta LOADER+$200,x
        lda ldimg+$300,x
        sta LOADER+$300,x
        lda ldimg+$400,x
        sta LOADER+$400,x
        lda ldimg+$500,x
        sta LOADER+$500,x
        inx
        bne -
        jmp ldcode

ldimg:
!pseudopc LOADER {
ldcode: lda #0                  ; a zx64mon from before a reset (RAM keeps
        sta MONZM               ; it): its "ZM" gone, so F5 loads it again
        jsr ufind               ; from this disk, with a clear screen
        ldx #0
        jsr fload               ; ZX64
        bcs +
        lda fuci                ; through the Ultimate's DOS, so the d64
        beq zxset               ; there is this build's: ZX64's loads too
        lda ureu                ; (3: by its REU)
        asl
        ora #1
zxset:  sta zxuci
        jsr hput                ; its helpers and second area in place,
        clc                     ; before $4000 takes the monitor
+       bcc +
        ldy #0                  ; not there: back to BASIC
-       lda nottxt,y
        beq ++
        jsr CHROUT
        iny
        bne -
++      rts
+       lda fjiffy
        ora fuci
        beq go                  ; a plain drive: the monitor waits for F5
        ldx #fn1-fnames
        jsr fload
        bcs nomon
        ldx #fn2-fnames
        jsr fload
        bcc go
nomon:  lda #0                  ; not both parts: F5 loads them
        sta MONZM
go:     sei                     ; zx64's start
        lda $ba                 ; the drive the boot file came from
        bne +
        lda #8
+       sta ZDEV
        lda #$7f                ; silence the CIA interrupts
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d

        ldy #HCHARS
        jsr ZHCALL
                                ; (X = 0, chars's)
cl:     lda #$80                ; the screen solid (the font's inverse space)
        sta $e000,x             ; and white, as the border: the frame round
        sta $e100,x             ; the ZX81's 32x24 picture (columns 0-3 and
        sta $e200,x             ; 36-39 of rows 0-23, all of row 24) stays
        sta $e300,x             ; so, in the border's colour (the Z80's
        lda #1                  ; setcol, at the first key wait: then the
        sta $d800,x             ; picture's cells the characters' colour,
        sta $d900,x             ; black, and blit's picture over them)
        sta $da00,x
        sta $db00,x
        inx
        bne cl

                                ; white border and background (A = 1)
        sta $d020
        sta $d021
        lda $dd02               ; VIC bank 3 ($C000-$FFFF)
        ora #3
        sta $dd02
        lda $dd00
        and #$fc
        sta $dd00
        jsr ZJINST              ; ZX64's JiffyDOS reader into place
        lda #$86                ; screen $E000, chars $D800 (under the I/O):
        sta $d018               ; $C000-$CFFF is left for the ZX81's 32K
        lda #$17                ; 24 rows, yscroll 7: rows 0-23 exactly fill
        sta $d011               ; the 192-line window
        lda #250
        sta $d012
        lda #$ff
        sta $d019
        lda #1
        sta $d01a               ; raster IRQ -> Z80 /INT, where it is wired
        lda #0
        sta MB
        sta MB+1
        lda zxuci               ; ZX64 came through the Ultimate's DOS:
        sta ZUCI                ; its loads may too
        lda #$35                ; I/O on, ROMs off
        sta $01
        jsr ZGO                 ; the Z80 runs: not back unless there is none

        lda #$37                ; no Z80
        sta $01
        jsr IOINIT
        jsr RESTOR
        jsr CINT
        ldx #0
-       lda noztxt,x
        beq +
        jsr CHROUT
        inx
        bne -
+       cli
        jmp ($a002)             ; BASIC's warm start: READY.


; The file fnames+X names (its length, then the name), to the address its
; first two bytes give; "LOADING NAME" on the screen. C=1: not there, a
; disk error, or a byte for a place it mustn't go: below $0400 (the zero
; page, the stack, the JiffyDOS reader), this loader, or the I/O chips.
; fjiffy: 1 if it came by JiffyDOS; fuci: 1 if by the Ultimate's DOS.
fload:  stx fidx
        lda #0
        sta fuci
        jsr fname
        ldy #0
-       lda lodtxt,y
        beq +
        jsr CHROUT
        iny
        bne -
+       ldy #0
-       lda (PTR),y
        jsr CHROUT
        iny
        cpy flen
        bne -
        lda #13
        jsr CHROUT
        lda ufound
        beq +
        jsr uload               ; from the Ultimate's DOS first
        bcc fviau
        ldx fidx                ; not this build's: the drive
        jsr fname
+       lda flen
        ldx PTR
        ldy PTR+1
        jsr SETNAM
        lda #2
        ldx $ba                 ; the drive ZX81 came from
        ldy #0
        jsr SETLFS
        jsr OPEN
        bcs fbad
        lda $ba
        ldx #$60                ; (SA 0)
        jsr jtalk
        lda JFLAG
        sta fjiffy
        bne +
        jsr jend                ; not JiffyDOS: the kernal's way
        ldx #2
        jsr CHKIN
        bcs fbad
+       jsr jbyte               ; the load address
        sta PTR
        jsr jbyte
        sta PTR+1
        lda JST
        and #$83
        bne fbad
fl:     lda JST
        and #$40                ; the last byte taken
        bne fok
        lda PTR+1
        cmp #$04
        bcc fbad
        cmp #>LOADER
        bcc +
        cmp #$e0
        bcc fbad
+       jsr jbyte
        ldy #0
        sta (PTR),y
        inc PTR
        bne +
        inc PTR+1
+       lda JST
        and #$83
        beq fl
fbad:   jsr fclose
        sec
        rts
fok:    jsr fclose
        clc
        rts
fviau:  inc fuci
        rts

; ZX64's helpers (from $4000, HPAGES pages) to the RAM under the I/O,
; $D000, and zx64's second area behind them (HILEN bytes) to HIDEST, RAM
; under the kernal (the Z80's ZX64HI), its 2K $FF where it has no code. RESTORE's NMI first to zx64's (an
; RTI; with the kernal out it goes through RAM $FFFA), and interrupts off
; while the I/O is out.
hput:   php
        sei
        lda #<ZNMI
        sta $0318
        sta $fffa
        lda #>ZNMI
        sta $0319
        sta $fffb
        lda #$34
        sta $01
        ldy #0
        sty PTR
        sty UPTR
        lda #$40
        sta PTR+1
        lda #$d0
        ldx #HPAGES
        jsr hpg                 ; the helpers, whole pages
        lda #>HIDEST            ; zx64's second area all $FF first (Y = 0):
        sta UPTR+1              ; an IN A,($FE) with A = $D8-$DE reads no
        lda #$ff                ; key held where there is no code, as it
        ldx #8                  ; did from the font's solid glyphs
-       sta (UPTR),y
        iny
        bne -
        inc UPTR+1
        dex
        bne -
        lda #>HIDEST            ; then zx64's second area, from the page
        ldx #>HILEN             ; after them, to RAM under the kernal: its
        jsr hpg                 ; whole pages,
-       cpy #<HILEN             ; and the rest
        beq +
        lda (PTR),y
        sta (UPTR),y
        iny
        bne -
+       lda #$37
        sta $01
        plp
        rts
hpg:    sta UPTR+1              ; X pages from PTR to page A (Y = 0)
        txa
        beq ++
-       lda (PTR),y
        sta (UPTR),y
        iny
        bne -
        inc PTR+1
        inc UPTR+1
        dex
        bne -
++      rts

; PTR, flen: the name of fnames+X.
fname:  txa
        clc
        adc #<(fnames+1)
        sta PTR
        lda #>(fnames+1)
        adc #0
        sta PTR+1
        lda fnames,x
        sta flen
        rts

; ---- the Ultimate's DOS (its Command Interface, target 1)
; ufound := 1 if the Command Interface answers and one of the places has
; zx64.d64: its DOS then stands in it.
ufind:  lda #0
        sta ufound
        sta uroot
        ldx #4                  ; $C9, four times (not an open bus by chance)
-       lda UCMD
        cmp #$c9
        beq +
        rts
+       dex
        bne -
        lda #$04                ; abort whatever was going on
        sta UCTL
        lda #$08                ; and clear an error
        sta UCTL
-       lda #<ucd               ; CHANGE_DIR /ROOT/zx64/zx64.d64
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
+       lda #<ucd2              ; target 2 to the folder, for ZX64's look at
        ldx #>ucd2              ; the d64 file (its BAM): /ROOT/zx64
        ldy #ucd2e-ucd2
        jsr usend
        ldx uroot
        lda uroots,x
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
        ldy #5                  ; "/zx64"
        jsr usend
        jsr ucmd
++      rts

; The file fnames+fidx (PTR, flen) from the Ultimate's DOS, as fload
; would. C=0 if it is this build's (its length and sum), C=1 if not, or
; not there. A byte for a place fload refuses isn't stored, and the file
; doesn't count.
uload:  lda #<uopen             ; OPEN_FILE (read) NAME.prg
        ldx #>uopen
        ldy #uopene-uopen
        jsr usend
        lda PTR
        ldx PTR+1
        ldy flen
        jsr usend
        lda #<uprg
        ldx #>uprg
        ldy #uprge-uprg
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
        jsr ubyte
        bcs uend
        sta PTR+1
uloop:  jsr ubyte
        bcs uend
        ldy PTR+1               ; the places fload refuses
        cpy #$04
        bcc ubadp
        cpy #>LOADER
        bcc +
        cpy #$e0
        bcc ubadp
+       ldy #0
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
        ldx fidx                ; its length and sum, after its name
        jsr fname
        ldy flen
        ldx #0
-       lda (PTR),y
        cmp ulen,x
        bne ++
        iny
        inx
        cpx #4
        bne -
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
ubyte:  lda UCTL
        bmi +                   ; data there
        and #$30
        cmp #$10                ; busy: wait
        beq ubyte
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

; Push the command built, wait for its reply: C=0 if its status is 00.
ucmd:   lda #$01
        sta UCTL
-       lda UCTL
        and #$30
        cmp #$10
        beq -
        ldy #0                  ; the reply's data: its first 7 bytes kept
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
; DOS loads it into the REU at 0; its length (the reply says it: "$  3A90
; BYTES LOADED TO REU ...") and load address must be this build's, so the
; fetch writes only where this build's file goes; then the fetch, and
; the sum from RAM. No REU load (an older Ultimate): the byte reader from
; now on.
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
        ldx fidx                ; PTR: the name, then this build's
        jsr fname               ; length, sum and load address
        ldy flen
        lda (PTR),y
        cmp ulen
        bne urbad
        iny
        lda (PTR),y
        cmp ulen+1
        bne urbad
        lda #<UPTR              ; the load address into UPTR
        sta $df02
        lda #0
        sta $df03
        ldx #2
        ldy #0
        jsr rfetch
        lda flen
        clc
        adc #4
        tay
        lda (PTR),y
        cmp UPTR
        bne urbad
        iny
        lda (PTR),y
        cmp UPTR+1
        bne urbad
        lda UPTR                ; the rest, from REU 2, to it
        sta $df02
        sta PTR
        lda UPTR+1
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
        php                     ; the sum from RAM: the ROMs out (ZX64MON2
        sei                     ; is under the kernal)
        lda #$35
        sta $01
        lda UPTR
        clc
        adc UPTR+1
        ldx #0
        bcc +
        inx
+       ldy #0
upage:  dec rcnt+1              ; whole pages
        bmi ulast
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
        lda #$37
        sta $01
        plp
        jmp uchk

; An REU fetch: X/Y (low/high) bytes from REU A (in its first 256) to the
; C64 address already in $DF02/$DF03.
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
ucd2:   !byte $02, $11, '/'
ucd2e:
udir:   !text "/zx64/zx64.d64"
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
uopene:
uprg:   !text ".prg"
uprge:
uread:  !byte $01, $04, $ff, $ff
ureade:
uclose: !byte $01, $03
uclosee:
ulreu:  !byte $01, $21, 0, 0, 0, 0, 0, 0, 1, 0  ; LOAD_REU to REU 0, up to 64K
ulreue:
ureu:   !byte 0                 ; 1: an REU answers
ubuf:   !fill 7, 0              ; a reply's first bytes
rcnt:   !word 0
ufound: !byte 0
uroot:  !byte 0
ucnt:   !byte 0
ust:    !byte 0, 0
ubad:   !byte 0
ulen:   !word 0                 ; (usum must follow: compared as one)
usum:   !word 0
fidx:   !byte 0

fclose: lda JFLAG               ; a JiffyDOS read: stop it, then as usual
        beq +
        lsr JFLAG
        jsr jend
+       jsr CLRCHN
        lda #2
        jmp CLOSE

fnames: !byte 4                 ; each name: its length, the name, then
        !pet "zx64"             ; this build's file's length, sum and load address
        !word ULEN0, USUM0, ULA0
fn1:    !byte 7
        !pet "zx64mon"
        !word ULEN1, USUM1, ULA1
fn2:    !byte 8
        !pet "zx64mon2"
        !word ULEN2, USUM2, ULA2
lodtxt: !pet "loading ", 0
nottxt: !pet "zx64 not loaded", 13, 0
noztxt: !pet 13, "no z80: zx64 needs the c64 cp/m", 13, "cartridge.", 13, 0
flen:   !byte 0
fjiffy: !byte 0
fuci:   !byte 0
zxuci:  !byte 0                 ; fuci for ZX64
ldend:
}
!if <HIDEST != 0 { !error "zx64's second area: HIDEST must be page aligned for hput's copy" }
!if ldend > LOADER + $600 { !error "the loader is more than the six pages copied" }

!if * > JCORE { !error "the stub runs into the JiffyDOS reader at JCORE" }
