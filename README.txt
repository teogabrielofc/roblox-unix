Roblox Unix 0.3
================

ISTO E UM PORT / ADAPTACAO PARA ROBLOX (LUAU) DO PROJETO LINUX-ON-SCRATCH.

Origem:
- Linux-On-Scratch (Its-Jakey): emulador de RISC-V em Scratch que roda um kernel
  Linux 6.1.14 real, com UART em 0x10000000 e RAM em 0x80000000.
  https://github.com/Its-Jakey/Linux-On-Scratch
- mini-rv32ima (cnlohr): emulador de referencia em C, de onde vem o device tree
  default64mbdtb, o layout de memoria e os CSRs de debug (0x136..0x139).
  https://github.com/cnlohr/riscv_emufun

O que foi feito aqui:
- O emulador RISC-V (RV32IMA + Zicsr + traps + CLINT/UART/SYSCON) foi REESCRITO
  do zero em Luau para rodar dentro do Roblox.
- O kernel (src/rom.bin, 4.263.000 bytes) e a DTB (src/dtb.bin, 1.536 bytes)
  foram extraidos do projeto Linux-On-Scratch.
- A CPU, a memoria (buffer de 64 MB) e o terminal sao nossos.

Creditos: kernel e imagem = Linux-On-Scratch (Its-Jakey); base do firmware/DTB =
mini-rv32ima (cnlohr). Este projeto nao e afiliado a Roblox.