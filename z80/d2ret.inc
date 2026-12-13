; d2ret.inc - DISPLAY-2's return with a key (the ROM's RET Z at $0260,
; patched to JP Z,d2ret). Shared by zx64, zx128 and zx128vic; each puts
; it in its own area. The includer provides the equates CDFLAG DEBOUNCE.
;
; On a ZX81 a program that calls DISPLAY-1 or DISPLAY-2 itself gets this
; return only in FAST mode: a key steady for two passes, DEBOUNCE run
; down. With the key still down, the next call comes back at once, before
; a frame passes. Here CDFLAG bit 7 is always clear, so a program in SLOW
; mode gets it too, while the IRQ counts FRAMES: a game that takes a key
; once FRAMES has moved (Artic's Planet of Death) took a held key every
; frame. So in SLOW mode a program's own call sets DEBOUNCE, as the
; editor does when it takes a key: the next call waits for the keys up
; and a new one down. The ROM's and this code's key waits (their calls
; come from below $4000), and FAST mode, as the ROM has them.
d2ret:  ex (sp),hl              ; who called
        ld a,h
        cp $40
        jr c,d2_rom
        ld a,(CDFLAG)
        and $40                 ; SLOW mode
        jr z,d2_rom
        ld (DEBOUNCE),a         ; ($40: not 0)
d2_rom: ex (sp),hl
        xor a                   ; A 0 and Z, as at the ROM's RET Z
        ret
