; zx64 - 6510 side: ZX64, which the boot file ZX81 (c64/stub.asm) loads
; and starts (LOAD "ZX81",8 and RUN).
;
; The boot file sets up the VIC for the ZX81 picture and puts the readers
; and zx64's second area in place (all of that runs once, so it is the
; boot file's), then calls zgo, which hands the bus to the Z80: it starts
; the ZX81 ROM. From then on the 6510 only wakes up when the Z80 hands the
; bus back with a command in the mailbox (LOAD, SAVE, the monitor's disk
; commands, the ROM again), does the disk I/O through the kernal and hands
; the bus back again.
;
; tools/build.py puts this at $0801 and the patched ROM and the Z80 code
; behind it, so the Z80 image lands at $1000-$3xxx, the JiffyDOS reader
; (c64/jcore.asm) at $3E00, and the helpers and zx64's second area at
; its end, from $4000, which the boot file puts in place. It gives the boot file the labels it needs
; (zgo, chars, nmi, dev) from this file's symbol list.

!cpu 6510

MB      = $3f00         ; mailbox (Z80 $2F00): +0 command, +1 status, +2 length, +3 name
SPZ80   = MB+$20        ; the Z80's SP as it handed over: its stack is from there up
ZXROM   = $1000         ; Z80 $0000
CHARSRC = ZXROM+$1e00   ; the ZX81 font in the ROM
DFZ80   = $5009         ; Z80 $4009, where a .P file goes
ELINE   = $5014         ; Z80 $4014, E_LINE: a .P file ends there
ubuf    = $0d                   ; ureuop's reply, 7 bytes (BASIC's $0D-$13: BASIC
                                ; never runs while zx64 does)
PTR     = $fb
UPTR    = $fd                   ; what usend sends (as DST, which the helpers use)
UCTL    = $df1c                 ; an Ultimate's Command Interface: control
UCMD    = $df1d                 ; (write) and state (read); a command's bytes
UDATA   = $df1e                 ; the reply's data
USTAT   = $df1f                 ; and its status
hA      = $0b                   ; hcall's A
hsav    = $0c                   ; hcall's $01
        !source "jcore.sym"     ; the JiffyDOS reader's labels (c64/jcore.asm)
st      = JST                   ; ST as a read left it: the kernal's or jget's

CMD_LOAD = 1
CMD_SAVE = 2
CMD_PRG  = 3            ; a PRG file to its own load address (the monitor, L)
CMD_DIR  = 4            ; the monitor's $: open the directory,
CMD_DIRL = 5            ; its next line (to MB+$80),
CMD_DIRC = 6            ; close it early
CMD_WRITE = 7           ; the monitor's W: memory to a PRG file
CMD_DCMD = 8            ; the monitor's @: a DOS command, the drive's status to MB+$80
CMD_ROM  = 9            ; F7 or F8: the ZX81 ROM again, from ZX64
ST_OK    = 0
ST_ERR   = 1            ; not found, or the drive reported an error
ST_BIG   = 2            ; the program would run into the Z80's stack
ST_NOTP  = 3            ; the file isn't a ZX81 program

SETNAM  = $ffbd
SETLFS  = $ffba
OPEN    = $ffc0
CLOSE   = $ffc3
CHKIN   = $ffc6
CHKOUT  = $ffc9
CLRCHN  = $ffcc
CHRIN   = $ffcf
CHROUT  = $ffd2

*= $0801
; The Z80's first start. It hands back with a command: on to cmd. Back at
; once, $4000 as it was: no Z80, back to the boot file (RTS).
zgo:    lda #$a5                ; Z80 $4000 (ERR_NR): the ROM's start
        sta $5000               ; writes over it
        lda #0
        sta $de00               ; start the Z80; it hands back with a command
        nop
        lda $5000
        cmp #$a5
        beq +
        jmp cmd
+       rts

; ------------------------------------------------------------ the Ultimate
; On a C64 Ultimate the boot file may have found zx64.d64 in a zx64 folder
; at the top of a stick (c64/stub.asm): then uci is 1, the Ultimate's DOS
; (its Command Interface, target 1) stands in the d64 and its second
; instance (target 2) in the folder. A file is read through the DOS, not
; the drive, if the drive's disk is the d64 file as it is now: their BAMs
; (18/0) alike. Not after another disk was mounted in the menu, nor for a
; moment after a SAVE: the drive writes its tracks into the file later.

; jbyte's (c64/jcore.asm) byte from the DOS, the last with JST $40 (a look
; ahead); none left: JST $42. Keeps X and Y. With the file in the REU
; (urmode), a fetch of one byte from there.
ubyte:  lda JST
        and #$42
        bne +++                 ; read to the end already
        bit urmode
        bmi ureb
        jsr uwait
        bpl ++                  ; none left
        lda UDATA
        pha
        jsr uwait               ; another after it?
        bmi +
        lda #$40                ; no: this one was the last. The DOS's status
        bit UCTL                ; after a READ is 00,OK (it may come a little
        bvc ++++                ; later); another says the read failed
        lda USTAT
        cmp #'1'
        lda #$40
        bcc ++++
        lda #$42
++++    sta JST
+       pla
+++     rts
--
++      lda #$42
        sta JST
        rts
!if ubyte != UBYTE { !error "ubyte must be at UBYTE (c64/jcore.asm)" }
ureb:   lda ucount
        ora ucount+1
        beq --                  ; none left
        lda #1                  ; one byte (the REU's length after a
        sta $df07               ; transfer: don't count on it)
        lda #$91                ; fetch it, now
        sta $df01
        lda ucount
        bne +
        dec ucount+1
+       dec ucount
        lda ucount
        ora ucount+1
        bne +
        lda #$40                ; the last
        sta JST
+       lda ureub
        rts

; Wait for the reply's next byte: N=1 when there is one, N=0 when there
; are none left. Data and state from one read of UCTL (a part arriving
; between two reads would look like "none left"); the parts after the
; first accepted on the way. "None there" is read twice: the Ultimate
; shows a new part's state a clock (~20 ns) before its data, and a read
; there would skip the part, or end the file early.
uwait:  lda UCTL
        bmi ++                  ; data there: N=1
        and #$30
        cmp #$10
        beq uwait               ; busy
        lda UCTL                ; again, microseconds later
        bmi ++
        and #$30
        cmp #$30
        beq +                   ; more to come
        lda #0                  ; the last part (or idle), read: N=0 (not
        rts                     ; the compare's N)
+       lda #$02                ; on to the next part
        sta UCTL
        bne uwait
++      rts

; The name in the mailbox through the DOS: NAME.prg opened, its read
; started, the first byte in first (JFLAG $80, C=0). C=1: not this way
; (no zx64.d64, the directory, another disk in the drive or the file
; behind it, or not in the d64).
utry:   lda uci
        beq unot
        lda MB+3
        cmp #'$'
        beq unot
        jsr ubam
        bcs unot
        ldx #uc_open            ; OPEN_FILE (read) NAME.prg
        jsr usend
        lda #<(MB+3)
        ldx #>(MB+3)
        ldy MB+2
        jsr usendx
        ldx #uc_prg
        jsr ucmdx
        bcs unot
        lda uci                 ; the boot's files by the REU: this one too
        and #2
        beq +
        jsr ureuop
        bcc ++
+       ldx #uc_read            ; READ_DATA, up to 64K
        jsr usend
        lda #$01
        sta UCTL
++      lda #$80
        sta JFLAG
        lda #0
        sta JST
        jsr ubyte
        sta first
        lda JST
        and #$02
        beq +
        jsr jclr                ; not even a byte
unot:   sec
        rts
+       clc
        rts


loop:   lda #0
        sta $de00               ; run the Z80 until it hands back
        nop                     ; required after the switch (Commodore's
                                ; CP/M guide, 6.6.1)
cmd:    lda MB                  ; take the command, so a stray write to
        ldx #0                  ; $DExx (Z80 $CExx) finds nothing to redo
        stx MB
        stx ubst                ; (ubam asks the drive again)
        cmp #CMD_LOAD
        beq doload
        cmp #CMD_SAVE
        bne +
        jmp dosave
+       jmp more                ; the monitor's, and the ROM again (see $0C00)

done:   lda #0
        sta ind                 ; no progress shown (the monitor's W uses sloop)
        lda #$35
        sta $01
        jmp loop

; ------------------------------------------------------------ LOAD
; Like the ROM's LOAD, read from $4009 up to E_LINE (which arrives with
; the system variables) and stop there, whatever follows in the file.
; Refused if the program wouldn't fit: report 4, nothing changed.
doload: lda #$36                ; kernal and I/O, not BASIC: RAM at
        sta $01                 ; $A000-$BFFF holds a 32K ZX81's
        jsr tryopen
        bcc got
        ldx MB+2                ; not found: try NAME.P
        cpx #15
        bcs notfound
        lda #'.'
        sta MB+3,x
        lda #'P'
        sta MB+4,x
        inx
        inx
        stx MB+2
        jsr tryopen
        bcc got
notfound:
        lda #ST_ERR
        sta MB+1
        jmp done

got:
        ldx #0                  ; the first 13 bytes, $4009-$4015, to hdr:
        lda first               ; E_LINE is the last two
hloop:  sta hdr,x
        inx
        cpx #13
        beq hdone
        lda st
        and #$c3                ; ended, or a read error, already
        bne rerr
        stx PTR                 ; (jget changes X)
        jsr jbyte
        ldx PTR
        jmp hloop
hdone:  ldy #H_ISPROG
        jsr hcall               ; a ZX81 program at all? (a PRG of code
        bcs rnotp               ; isn't)
        lda hdr+11              ; E_LINE: does the program fit? Checked
        ldx hdr+12              ; before anything is written, so a refused
        ldy #H_SETEND
        jsr hcall               ; load leaves the ZX81 as it was
        bcs rbig
        ldx #12
-       lda hdr,x
        sta DFZ80,x
        dex
        bpl -
        lda #<(DFZ80+13)
        sta PTR
        lda #>(DFZ80+13)
        sta PTR+1
        ldy #H_PINIT
        jsr hcall               ; the top row shows how far it is
rloop:  lda PTR                 ; at E_LINE: done, whatever follows
        cmp eend
        lda PTR+1
        sbc eend+1
        bcs rok
        bit urmode              ; the file in the REU: the rest at once
        bpl +
        jmp rfast
+       lda st
        and #$c3                ; the file ended before E_LINE, or an error
        bne rerr
        jsr jbyte
        ldy #0
        sta (PTR),y
        jsr pstep
        inc PTR
        bne rloop
        inc PTR+1
        jmp rloop

rok:    lda #ST_OK
        beq rend
rbig:   lda #ST_BIG
        bne rend
rnotp:  lda #ST_NOTP
        bne rend
rerr:   lda #ST_ERR
rend:   sta MB+1
        jsr jclr
        lda #2
        jsr CLOSE
        jmp done

; Open the name in the mailbox and read the first byte.
; C=0: open, the byte is in first. C=1: not found (file closed again).
tryopen:
        jsr utry                ; through an Ultimate's DOS, if it can
        bcs +
        rts
+       lda MB+2
        ldx #<(MB+3)
        ldy #>(MB+3)
        jsr SETNAM
        lda #2
        ldy #0                  ; SA 0: the raw bytes, no load address
        jsr kopen
        bcs tofail
        ldx #$60
        jsr ktalk
        bcs tofail
        jsr jbyte
        sta first
        lda st
        and #$83
        bne tofail
        clc
        rts
tofail:
        jsr jclr
        lda #2
        jsr CLOSE
        sec
        rts

; OPEN file A (its SA Y) on the drive, the name set. C=1: it failed.
kopen:  sta kla
        ldx dev
        jsr SETLFS
        jmp OPEN

; The open file kla, SA X ($60 + SA), made to talk: by JiffyDOS if the
; drive speaks it, else the kernal's CHKIN. C=1: it failed.
ktalk:  lda dev
        jsr jtalk
        lda JFLAG
        bne +
        jsr jend                ; the kernal's way
        ldx kla
        jmp CHKIN
+       clc
        rts

; CLRCHN, and before it the end of a JiffyDOS read (the kernal's CLRCHN
; only knows about its own CHKIN).
jclr:   lda JFLAG
        beq ++
        bpl +
        jsr uclose              ; the Ultimate's DOS
        lda #0
        sta JFLAG
        beq ++
+       lsr JFLAG
        jsr jend
++      jmp CLRCHN

; The bar's step for each byte (LOAD, SAVE, F5's files, F7): its helper
; (hpstep) every 16th. Changes Y then.
pstep:  dec pcnt
        bne +
        ldy #H_PSTEP
        jmp hcall
+       rts

; Helper Y (H_*, htab) in the RAM under the I/O: called with $01 = $34
; and interrupts off (no IRQ is enabled while the 6510 works; RESTORE's
; NMI goes through RAM $FFFA to nmi). A, X, Y in; A, X, Y, C, Z, N out.
hcall:  sei
        sta hA
        lda $01
        sta hsav
        lda #$34
        sta $01
        lda #>(hback-1)
        pha
        lda #<(hback-1)
        pha
        lda htab+1,y
        pha
        lda htab,y
        pha
        lda hA
        rts
hback:  php
        pha
        lda hsav
        sta $01
        pla
        plp
        rts

; ------------------------------------------------------------ SAVE
; Write $4009 up to E_LINE as "@0:NAME" (replacing an old one), then ask
; the drive whether it went well: a full or write-protected disk shows up
; only on the error channel.
dosave: lda #$36
        sta $01
        jsr wopen               ; "@0:NAME,P,W" (see $0C00)
        bcs sfail
        lda #<DFZ80
        sta PTR
        lda #>DFZ80
        sta PTR+1
        lda ELINE
        ldx ELINE+1
        ldy #H_SETEND
        jsr hcall
        ldy #H_PINIT
        jsr hcall
sloop:  lda PTR
        cmp eend
        lda PTR+1
        sbc eend+1
        bcs sdone
        ldy #0
        lda #$35                ; the RAM, not the kernal, above C64 $E000
        sta $01                 ; (the monitor's W there: zx64's screen,
        lda (PTR),y             ; its second area, zx64mon2)
        ldx #$36
        stx $01
        jsr CHROUT
        jsr pstep
        inc PTR
        bne sloop
        inc PTR+1
        jmp sloop
sdone:  jsr CLRCHN
        lda #2
        jsr CLOSE
        jsr drvok
        bcs sfail2
        lda #ST_OK
        sta MB+1
        jmp done
sfail:  jsr CLRCHN
        lda #2
        jsr CLOSE
sfail2: lda #ST_ERR
        sta MB+1
        jmp done

; Read the drive's error channel. C=0 if it says "00", C=1 otherwise.
drvok:  lda #0
        jsr SETNAM
        lda #15
        ldx dev
        ldy #15
        jsr SETLFS
        jsr OPEN
        bcs dbad
        ldx #15
        jsr CHKIN
        bcs dbad
        jsr CHRIN
        cmp #'0'
        bne dbad
        jsr CHRIN
        cmp #'0'
        bne dbad
        jsr CLRCHN
        lda #15
        jsr CLOSE
        clc
        rts
dbad:   jsr CLRCHN
        lda #15
        jsr CLOSE
        sec
        rts

nmi:    rti

dev:    !byte 8
first:  !byte 0
eend:   !word 0
sph:    !byte 0
hdr:    !fill 13,0
sname:  !fill 24,0
tot:    !word 0                 ; the progress: bytes in all, the running
acc:    !word 0                 ; sum, sixteenths shown, bytes for the
units:  !byte 0                 ; spinner, its step, and whether to show
bcnt:   !byte 0
spn:    !byte 0
ind:    !byte 0
pcnt:   !byte 16              ; pstep's count to its helper
kla:    !byte 0                 ; kopen's file

; No CP/M cartridge (the write to $DE00 did nothing): back to BASIC.

; The read's end: what's left of it dropped (LOAD stops at E_LINE), then
; CLOSE_FILE.
uclose: lsr urmode              ; (the REU's file read or not)
        lda #$04                ; abort
        sta UCTL
-       lda UCTL                ; idle, the abort handled
        and #$34
        bne -
        ldx #uc_close
; A command from uctab+X, pushed: C=0 if its status starts with 0.
ucmdx:  jsr usend
; Push the command built, wait, read its status: C=0 if it starts with 0
; (or there is none).
ucmd:   lda #$01
        sta UCTL
-       lda UCTL
        and #$30
        cmp #$10
        beq -
        lda #'0'
        bit UCTL
        bvc +
        lda USTAT
+       cmp #'1'
        lda #$02                ; done with it
        sta UCTL
        rts

; The bytes of uctab+X (its length first) into the command being built.
usend:  lda uctab,x
        tay
        inx
        txa
        clc
        adc #<uctab
        ldx #>uctab
        bcc usendx
        inx
; Y bytes from A/X (low/high) into the command being built.
usendx: sta UPTR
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

uctab:                          ; the DOS's commands: a length, the bytes
uc_open = * - uctab
        !byte 3, $01, $02, $01  ; OPEN_FILE, read (the name follows)
uc_prg = * - uctab
        !byte 4
        !text ".prg"
uc_read = * - uctab
        !byte 4, $01, $04, $ff, $ff     ; READ_DATA, up to 64K
uc_close = * - uctab
        !byte 2, $01, $03       ; CLOSE_FILE
uc_lreu = * - uctab
        !byte 10, $01, $21, 0, 0, 0, 0, 0, 0, 1, 0      ; LOAD_REU at 0, up to 64K
uc_bopen = * - uctab
        !byte 11, $02, $02, $01 ; target 2: zx64.d64
        !text "zx64.d64"
uc_seek = * - uctab
        !byte 6, $02, $06, $00, $65, $01, $00   ; FILE_SEEK to 18/0
uc_bread = * - uctab
        !byte 4, $02, $04, $00, $01     ; 256 bytes
uc_bclose = * - uctab
        !byte 2, $02, $03
ub_hash: !pet "#"
ub_u1:  !pet "u1 3 0 18 0"
ub_u1e:
uci:    !byte 0                 ; 1: the boot file found zx64.d64; 3: and
                                ; ZX64 came by the REU
urmode: !byte 0                 ; $80: ubyte's file is in the REU
ucount: !word 0                 ; its bytes still to come
ureub:  !byte 0                 ; where the REU puts each
ubdiff: !byte 0
ubcnt:  !byte 0
ubst:   !byte 0                 ; ubam's answer this command: 0 not yet
ucnt:   !byte 0

!if * > $0bfe { !error "6510 code overflows into $0BFE, where the Z80 puts a keyboard row (IN A,($FE), A = $FB)" }

; The Z80 puts keyboard rows at $0BFE, $0DFE and $0EFE (see mirror in
; z80/zx64.asm): more 6510 code goes between them.
*= $0c00

; ------------------------------------------------------------ the monitor's
; Commands 3-8, for zx64mon (z80/mon.asm): loading a file to its own
; address, the directory a line at a time, writing memory to a file, DOS
; commands and the drive's status; and 9, the ROM again (dorom). The mailbox: +2 the name's
; length, +3 the name; +$22 a start (C64), +$24 an end (C64, the byte
; after), +$26 1: load at +$22, not the file's own address; lines come
; back at +$80, ended by 0.
more:   sec
        sbc #CMD_PRG
        cmp #7
        bcs +
        asl
        tax
        lda mtab+1,x
        pha
        lda mtab,x
        pha
        rts
+       jmp loop
mtab:   !word doprg-1, dodir-1, dodirl-1, dodirc-1, dowrite-1, docmd-1, dorom-1

; The ZX81 ROM again, when a program has written over it (F7 or F8): ZX64
; (the file named in the mailbox), its bytes for Z80 $0000-$1FFF, skipping the
; load address and the loader before them. The bar across all of it. Read
; into the ZX81's RAM first (the reset clears it anyway), clear of the
; Z80's stack, and copied into place only if its sum is this build's
; (ROMSUM, as romsum_v): a boot file from another build would jump into
; zx64 at the wrong places. If not: why, on the top row (rmsg), ST_ERR.
dorom:  lda #$36
        sta $01
        ldy #H_RCHK
        jsr hcall               ; zx64's own copy of the sum changed: zx64
        beq +                   ; itself was written over, which no ROM
        ldx #rm_z64t-rmsgs      ; from the disk puts right
rm_st:  ldy #H_RMSG
        jsr hcall
        lda #ST_ERR
        sta MB+1
        jmp done
+       jsr tryopen             ; (it reads the load address's first byte)
        ldx #rm_none-rmsgs
        bcs rm_st
        ldy #H_RPICK
        jsr hcall
        lda #<$2800             ; $0800 to skip, $2000 to keep
        sta tot
        lda #>$2800
        sta tot+1
        ldy #H_PZERO
        jsr hcall
        lda #0                  ; PTR counts the $0800 down
        sta PTR
        lda #>$0800
        sta PTR+1
rskip:  jsr jbyte
        jsr pstep
        lda PTR
        bne +
        dec PTR+1
+       dec PTR
        lda PTR
        ora PTR+1
        bne rskip
        lda rbuf                ; PTR = the buffer (its low byte is 0)
        sta PTR+1
rrom:   jsr jbyte
        ldy #0
        sta (PTR),y
        jsr pstep
        inc PTR
        bne rrom
        ldy #H_REND8K
        jsr hcall
        bne rrom
        lda st
        and #$83                ; a time-out or no device: it may be wrong
        beq +
        ldx #rm_err-rmsgs
        bne rm_bad
+       ldy #H_RSUM
        jsr hcall
        beq +
        ldx #rm_other-rmsgs
rm_bad: ldy #H_RMSG
        jsr hcall
        jmp rerr                ; (closes the file)
+       ldy #H_RCOPY
        jsr hcall
        jmp rok

; A PRG file, the name in the mailbox, to the C64 address its first two
; bytes give (the monitor itself: zx64mon to $4000, zx64mon2 to $F000),
; or to +$22. Never into the 6510's page ($0000-$0FFF) or the I/O chips
; ($D000-$DFFF): report D. +$22 and +$24 say where it went.
doprg:  lda #$36
        sta $01
        jsr tryopen
        bcc +
        jmp notfound
+       lda first
        sta PTR
        jsr jbyte
        sta PTR+1
        lda MB+$26
        beq +
        lda MB+$22
        sta PTR
        lda MB+$23
        sta PTR+1
+       lda PTR
        sta MB+$22
        lda PTR+1
        sta MB+$23
        lda MB+$27              ; the monitor's own files: the top row's bar,
        beq pgo                 ; across both (1: the first, its total at
        cmp #2                  ; +$28; 2: the second, going on)
        beq +
        lda MB+$28
        sta tot
        lda MB+$29
        sta tot+1
        ldy #H_PZERO
        jsr hcall
+       lda #1
        sta ind
pgo:    bit urmode              ; the file in the REU: the rest at once
        bpl ploop
        jmp pfast
ploop:  lda st
        and #$c3                ; ended, or an error
        bne pend
        jsr jbyte
        pha
        lda PTR+1
        cmp #$10
        bcc pbad
        and #$f0
        cmp #$d0
        beq pbad
        pla
        ldy #0
        sta (PTR),y
        jsr pstep
        inc PTR
        bne ploop
        inc PTR+1
        jmp ploop
pbad:   pla
        jmp rerr
pend:   lda PTR
        sta MB+$24
        lda PTR+1
        sta MB+$25
        lda st
        and #$83                ; an error, not just the end
        beq +
        jmp rerr
+       jmp rok

; "@0:" + the name + ",P,W", opened as 2 for writing. C=1: it failed.
wopen:  ldy #H_WNAME
        jsr hcall               ; the name, its length in A
        ldx #<sname
        ldy #>sname
        jsr SETNAM
        lda #2
        ldx dev
        ldy #2
        jsr SETLFS
        jsr OPEN
        bcs +
        ldx #2
        jsr CHKOUT
+       rts

; Memory from +$22 up to +$24 as a PRG file: +$22 is its load address.
dowrite:
        lda #$36
        sta $01
        jsr wopen
        bcc +
        jmp sfail
+       lda MB+$22
        sta PTR
        jsr CHROUT
        lda MB+$23
        sta PTR+1
        jsr CHROUT
        lda MB+$24
        sta eend
        lda MB+$25
        sta eend+1
        jmp sloop               ; as SAVE: the bytes, then the drive's word

; The open file into the REU (LOAD_REU at 0) and the REU set up to give
; it to ubyte a byte at a time: the C64 address fixed on ureub, from REU
; 0 on. C=0: so (urmode $80, ucount its length from the reply, "$  3A90
; BYTES LOADED TO REU ..."). C=1: refused (an older Ultimate), the file
; as it was: read it the other way.
ureuop: ldx #uc_lreu
        jsr usend
        lda #$01
        sta UCTL
-       lda UCTL
        and #$30
        cmp #$10
        beq -                   ; busy
        ldy #0                  ; the reply's first 7 bytes
-       lda UCTL
        bpl +
        lda UDATA
        cpy #7
        bcs -
        sta ubuf,y
        iny
        bne -
+       ldx #'0'
        bit UCTL
        bvc +
        ldx USTAT
+       lda #$02                ; done with it
        sta UCTL
        cpx #'1'
        bcs +++
        ldy #H_UPARSE           ; ucount from the reply
        jsr hcall
        lda #<ureub
        sta $df02
        lda #>ureub
        sta $df03
        lda #0
        sta $df04
        sta $df05
        sta $df06
        sta $df08
        lda #$80                ; the C64 address fixed
        sta $df0a
        sec
        ror urmode
        clc
+++     rts

!if * > $0dfe { !error "6510 code overflows into $0DFE, where the Z80 puts a keyboard row (IN A,($FE), A = $FD)" }

*= $0e00

; The directory, "$" opened as a BASIC program: its lines one at a time,
; the blocks (2 bytes) then the text, at +$80. ST_ERR: no more (closed).
dodir:  lda #$36
        sta $01
        jsr tryopen
        bcc +
        jmp notfound
+       jsr jbyte               ; the load address' high byte
        jsr jclr                ; (then the kernal's: a TALK a line)
        lda #ST_OK
        sta MB+1
        jmp done
dodirl: lda #$36
        sta $01
        ldx #2
        jsr CHKIN
        bcs dlend
        jsr jbyte                 ; the link: 0 0 at the end
        sta first
        jsr jbyte
        ora first
        beq dlend
        jsr jbyte
        sta MB+$80
        jsr jbyte
        sta MB+$81
        ldy #2
-       jsr jbyte
        beq +
        sta MB+$80,y
        iny
        cpy #66
        bcc -
+       lda #0
        sta MB+$80,y
        jsr CLRCHN
        lda #ST_OK
        sta MB+1
        jmp done
dlend:  jsr CLRCHN
dodirc: lda #$36                ; the kernal in: RUN/STOP in $ comes here
        sta $01                 ; straight from done's $35
        lda #2
        jsr CLOSE
        jsr CLRCHN
        lda #ST_ERR
        sta MB+1
        jmp done



; LOAD's rest, PTR up to E_LINE (eend), from the REU in one fetch: the
; REU's address is where ubyte left it. The file ends before E_LINE
; (ucount too small): an error, as rloop's.
rfast:  lda eend
        sec
        sbc PTR
        sta $df07
        lda eend+1
        sbc PTR+1
        sta $df08
        lda ucount              ; enough left? (the REU reads the length
        cmp $df07               ; back as written)
        lda ucount+1
        sbc $df08
        bcs +
        jmp rerr
+       jsr rgo
        jmp rok

; The fetch set up in $DF07/$DF08 (the length) and the REU's address: to
; PTR on, both addresses counting up.
rgo:    lda PTR
        sta $df02
        lda PTR+1
        sta $df03
        lda #0
        sta $df0a
        lda #$91
        sta $df01
        rts

; doprg's rest from the REU in one fetch, to PTR on, if it stays where
; ploop would put it: from $1000, not on the I/O ($D000-$DFFF), not past
; $FFFF. Else ploop, a byte at a time (and its error where it comes).
pfast:  lda PTR                 ; the end, exclusive: PTR + ucount
        clc
        adc ucount
        sta eend
        lda PTR+1
        adc ucount+1
        sta eend+1
        bcs +                   ; past $FFFF
        lda PTR+1
        cmp #$10
        bcc +
        cmp #$e0
        bcs pfgo                ; from $E000 on
        lda eend+1              ; below $E000: must end by $D000
        cmp #$d0
        bcc pfgo
        bne +
        lda eend
        beq pfgo
+       jmp ploop
pfgo:   lda ucount
        sta $df07
        lda ucount+1
        sta $df08
        jsr rgo
        lda eend                ; pend: the end, st 0 (no error)
        sta PTR
        lda eend+1
        sta PTR+1
        jmp pend


!if * > $0efe { !error "6510 code overflows into $0EFE, where the Z80 puts a keyboard row (IN A,($FE), A = $FE)" }

*= $0f00

; A DOS command (+2, +3; none: just the status), then the drive's status
; line at +$80.
docmd:  lda #$36
        sta $01
        lda MB+2
        ldx #<(MB+3)
        ldy #>(MB+3)
        jsr SETNAM
        lda #15
        ldx dev
        ldy #15
        jsr SETLFS
        jsr OPEN
        bcs dcbad
        ldx #15
        jsr CHKIN
        bcs dcbad
        ldy #0
-       jsr jbyte
        cmp #13
        beq +
        sta MB+$80,y
        iny
        lda st
        and #$42                ; the end, or nothing there
        bne +
        cpy #60
        bcc -
+       lda #0
        sta MB+$80,y
        jsr CLRCHN
        lda #15
        jsr CLOSE
        lda #ST_OK
        sta MB+1
        jmp done
dcbad:  jsr CLRCHN
        lda #15
        jsr CLOSE
        lda #ST_ERR
        sta MB+1
        jmp done

rbuf:   !byte 0                 ; dorom's buffer, its high byte (C64)

; The drive's BAM (18/0: "#" as 3, U1 on 15, by JiffyDOS if it can)
; against the d64 file's (target 2, from $16500, read first, so the bus
; waits on nothing). C=0: alike.
ubam:   lda ubst                ; asked already for this command:
        beq +                   ; the same answer (NAME, then NAME.P)
        lsr
        rts
+       ldx #uc_bopen
        jsr ucmdx
        bcc +
        jmp ubno
+       ldx #uc_seek
        jsr ucmdx
        bcs ubclose
        ldx #uc_bread
        jsr usend
        lda #$01
        sta UCTL
-       lda UCTL                ; the 256 bytes in
        and #$30
        cmp #$10
        beq -
        lda #1
        ldx #<ub_hash
        ldy #>ub_hash
        jsr SETNAM
        lda #3
        sta ubdiff              ; (3: no drive, unless the reads go)
        tay
        jsr kopen
        bcs +
        lda #ub_u1e-ub_u1
        ldx #<ub_u1
        ldy #>ub_u1
        jsr SETNAM
        lda #15
        tay
        jsr kopen
        bcs +
        ldx #$63
        jsr ktalk
        bcs +
        lda #0
        sta ubdiff
        sta ubcnt
-       jsr jbyte
        cmp UDATA
        beq ++++
        inc ubdiff
++++    inc ubcnt
        bne -
+       jsr jclr
        lda #3
        jsr CLOSE
        lda #15                 ; (15 last: it closes all the drive's)
        jsr CLOSE
        lda #$02                ; done with the file's 256
        sta UCTL
        lda ubdiff
        cmp #1                  ; C=0: none differ
        bcc +
ubclose:
        sec
+       php
        ldx #uc_bclose
        jsr ucmdx
        plp
        !byte $24               ; (BIT zp: skips the SEC)
ubno:   sec
        lda #1                  ; kept: 2 alike, 3 not
        rol
        sta ubst
        lsr
        rts


!if * > $1000 { !error "6510 code overflows into the Z80 image at $1000" }

; ------------------------------------------------------------ under the I/O
; Helpers that need neither the kernal nor the I/O, in the RAM under the
; I/O ($D000-$D7FF, the font above them): the Z80 sees the I/O there, so
; no program reaches them. They travel at ZX64's end (from $4000, where
; the monitor files land later), zx64's second area behind them; the boot
; file puts both in place. Called through hcall.
*= $1000
!pseudopc $d000 {
htab:   !word setend-1, chars-1, pinit-1, pzero-1, hpstep-1, isprog-1
        !word rend8k-1, rsum-1, rchk-1, rpick-1, rmsg-1, rcopy-1, wname-1
        !word uparse-1
H_SETEND = 0
H_CHARS = 2
H_PINIT = 4
H_PZERO = 6
H_PSTEP = 8
H_ISPROG = 10
H_REND8K = 12
H_RSUM = 14
H_RCHK = 16
H_RPICK = 18
H_RMSG = 20
H_RCOPY = 22
H_WNAME = 24
H_UPARSE = 26

; ureuop's: ucount from the LOAD_REU reply's count in ubuf+1-6 (hex,
; spaces before it).
uparse:
        lda #0                  ; the count, hex, spaces before it
        sta ucount
        sta ucount+1
        ldx #1
--      lda ubuf,x
        ldy #4
-       asl ucount
        rol ucount+1
        dey
        bne -
        cmp #$3a                ; C: a letter
        and #$0f
        bcc +
        adc #8                  ; (+9) A-F, a-f: 10-15
+       ora ucount
        sta ucount
        inx
        cpx #7
        bne --
        rts

; A/X = E_LINE -> eend, as a C64 address. C=1 if E_LINE makes no sense
; (not past the system variables) or the program would run into the
; Z80's stack, which is in use from SPZ80 up while the 6510 loads.
setend: sta eend
        txa
        clc
        adc #$10
        sta eend+1
        cmp #$50
        bcc ++
        bne +
        lda eend
        cmp #$80
        bcc ++
+       lda SPZ80+1             ; SP as a C64 address, minus eend:
        clc                     ; carry set if eend <= SP
        adc #$10
        sta sph
        lda SPZ80
        cmp eend
        lda sph
        sbc eend+1
        bcc ++
        clc
        rts
++      sec
        rts

; The charset at $D800, here under the I/O: the VIC sees this RAM (in its
; bank 3 there is no character ROM), the Z80 never does, so no program's
; write reaches it. From the ROM's font: 0-63 the ZX81 font, 128-191
; inverse, 64-127 blank, 192-255 solid. At the start, and again with the
; ROM (rcopy), as the ROM's font may have changed. Leaves X = 0.
FONT    = $d800
chars:  ldx #0
cs:     lda CHARSRC,x
        sta FONT,x
        eor #$ff
        sta FONT+$400,x
        lda CHARSRC+$100,x
        sta FONT+$100,x
        eor #$ff
        sta FONT+$500,x
        lda #0
        sta FONT+$200,x
        sta FONT+$300,x
        lda #$ff
        sta FONT+$600,x
        sta FONT+$700,x
        inx
        bne cs
        rts

; LOAD and SAVE show how far they are on the top row of the ZX81's
; picture, which the Z80 has set up: " LOADING NAME", an empty bar of 8
; cells at BAR, the spinner's cell at SPIN (the row inverse, the bar
; white). The bar fills black from the left, a half cell, 1/16, at a
; time, by a running sum (16 for each byte, the total taken off each
; time it is reached: no dividing); the spinner turns
; every 128 bytes. pinit: from PTR to eend; pzero: tot as it is (both
; round tot down to whole 16s); hpstep: 16 bytes more, called by the low
; pstep every 16th byte.
BAR     = $e01a                 ; Z80 $D01A: row 0, column 22
SPIN    = $e023                 ; column 31
pinit:  lda eend
        sec
        sbc PTR
        sta tot
        lda eend+1
        sbc PTR+1
        sta tot+1
pzero:  lda tot
        and #$f0                ; whole 16s: pstep's groups
        sta tot
        ora tot+1
        bne +
        inc tot                 ; nothing to do: no dividing by 0
+       lda #0
        sta acc
        sta acc+1
        sta units
        sta bcnt
        sta spn
        lda #16
        sta pcnt
        lda #1
        sta ind
        rts
hpstep: lda #16
        sta pcnt
        lda ind
        beq pdone
        inc acc+1               ; 16 bytes of 16
pchk:   lda acc                 ; another 1/16 reached?
        cmp tot
        lda acc+1
        sbc tot+1
        bcc pspn
        lda acc
        sbc tot
        sta acc
        lda acc+1
        sbc tot+1
        sta acc+1
        inc units
        lda units
        cmp #17
        bcs pchk
        sec                     ; cell (units-1)/2: a half if units is odd,
        sbc #1                  ; then full
        lsr
        tax
        lda #$05                ; ZX81 5: the left half black
        bcc +
        lda #$80                ; an inverse space: all black
+       sta BAR,x
        jmp pchk
pspn:   inc bcnt
        lda bcnt
        and #$07                ; 8 groups: 128 bytes
        bne pdone
        ldx spn
        inx
        txa
        and #7
        sta spn
        tax
        lda spglyph,x
        sta SPIN
pdone:  rts
spglyph:                        ; inverse: a quarter, half, three
        !byte $81,$83,$04,$00,$01,$03,$84,$80   ; quarters, full, and back

; C=1 if hdr (the file's first 13 bytes, $4009-$4015) isn't the start of
; a ZX81 program: D_FILE from $407D (past the system variables), VARS
; not before it, E_LINE after VARS. Every .P passes; code doesn't. VERSN
; isn't looked at: the ROM never reads it, and some .P files have 1 there.
isprog: lda hdr+3               ; D_FILE >= $407D
        cmp #$7d
        lda hdr+4
        sbc #$40
        bcc ip_no
        lda hdr+7               ; VARS >= D_FILE
        cmp hdr+3
        lda hdr+8
        sbc hdr+4
        bcc ip_no
        lda hdr+7               ; VARS < E_LINE: C=0
        cmp hdr+11
        lda hdr+8
        sbc hdr+12
        rts
ip_no:  sec
        rts

; dorom's: inc PTR+1; Z once PTR has gone past the buffer's 8K.
rend8k: inc PTR+1
        lda PTR+1
        sec
        sbc rbuf
        cmp #$20
        rts

; Z if the buffer's bytes from 5 on add up to ROMSUM (as romsum in
; z80/zx64.asm: $0000-$0004 are the calculator's).
rsum:   lda #5
        sta PTR
        lda rbuf
        sta PTR+1
        lda #0
        sta acc
        sta acc+1
        tay
-       lda (PTR),y
        clc
        adc acc
        sta acc
        bcc +
        inc acc+1
+       inc PTR
        bne -
        jsr rend8k
        bne -
rs_cmp: lda acc
        cmp #<ROMSUM
        bne +
        lda acc+1
        cmp #>ROMSUM
+       rts

; Z if romsum_v, zx64's copy of the sum, is still this build's.
rchk:   lda ROMSUMV
        sta acc
        lda ROMSUMV+1
        sta acc+1
        jmp rs_cmp

; The buffer for dorom: Z80 $4000, or $6000 if the Z80's stack is in
; that 8K (its SP as it handed over, and the bytes above it).
rpick:  ldx #$50
        lda SPZ80+1
        cmp #$3f
        bcc +
        cmp #$60
        bcs +
        ldx #$70
+       stx rbuf
        rts

; X: a message (rmsgs): MSGBUF as the top row, the text from column 1.
rmsg:   ldy #31
        lda #$80                ; inverse spaces
-       sta MSGBUF,y
        dey
        bpl -
        iny
-       lda rmsgs,x
        beq +
        sta MSGBUF+1,y
        inx
        iny
        bne -
+       rts

        !source "romsg.a"       ; rmsgs, dorom's messages (tools/build.py)

; dorom's: the buffer's 8K to the ROM's place, and the charset from it.
DST     = $fd
rcopy:  lda #0
        sta PTR
        sta DST
        tay
        lda rbuf
        sta PTR+1
        lda #>ZXROM
        sta DST+1
        ldx #$20
-       lda (PTR),y
        sta (DST),y
        iny
        bne -
        inc PTR+1
        inc DST+1
        dex
        bne -
        jmp chars

; The name for wopen in sname: "@0:" + the name + ",P,W"; its length in A.
wname:  ldx #0
        lda #'@'
        sta sname,x
        inx
        lda #'0'
        sta sname,x
        inx
        lda #':'
        sta sname,x
        inx
        ldy #0
-       lda MB+3,y
        sta sname,x
        inx
        iny
        cpy MB+2
        bne -
        ldy #0
-       lda pw,y
        sta sname,x
        inx
        iny
        cpy #4
        bne -
        txa
        rts
pw:     !text ",P,W"

hend:
}
!if hend > FONT { !error "the helpers overflow the RAM under the I/O, into the font at $D800" }
