option casemap:none

.code

probe_xmm proc frame
    ; reserve shadow space, ten aligned saves and the lane buffer pointer
    sub rsp, 200
    .allocstack 200

    slot = 32
    for reg, <xmm6,xmm7,xmm8,xmm9,xmm10,xmm11,xmm12,xmm13,xmm14,xmm15>
        movaps [rsp+slot], reg
        .savexmm128 reg, slot
        slot = slot + 16
    endm
    .endprolog

    mov [rsp+192], rdx

    slot = 0
    for reg, <xmm6,xmm7,xmm8,xmm9,xmm10,xmm11,xmm12,xmm13,xmm14,xmm15>
        movups reg, [rdx+slot]
        slot = slot + 16
    endm

    call rcx

    mov rdx, [rsp+192]
    slot = 0
    for reg, <xmm6,xmm7,xmm8,xmm9,xmm10,xmm11,xmm12,xmm13,xmm14,xmm15>
        movups [rdx+slot], reg
        movaps reg, [rsp+32+slot]
        slot = slot + 16
    endm

    add rsp, 200
    ret
probe_xmm endp

end
