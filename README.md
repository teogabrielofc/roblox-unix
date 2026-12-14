# Roblox Unix

**Jogue agora:** [RV32 — Linux de verdade](https://www.roblox.com/games/80836083052763)

**Linux 6.1.14 (RISC-V, nommu) rodando dentro do Roblox.**

Um emulador **RV32IMA + Zicsr** escrito do zero em Luau, com CLINT, UART 16550 e SYSCON,
capaz de bootar um kernel Linux real até um shell de root — tudo dentro de um LocalScript.

```
Welcome to Linux On Scratch!
Jan  1 00:01:01 login[30]: root login on 'console'
~ # uname -a
Linux buildroot 6.1.14mini-rv32ima #19 ... riscv32 GNU/Linux
~ # ls
fizzbuzz.js  readme.txt
```

## Como rodar
1. Abra `RobloxUnix.rbxlx` no Roblox Studio e aperte **Play**.
2. Digite `linux`.
3. Espere o boot (~1-2 min; o emulador roda ~110 mil instruções por frame).
4. Quando aparecer `~ #`, é Linux de verdade: `uname -a`, `ls`, `cat readme.txt`, `ps`...

## O que está implementado
- RV32I + **M** (mul/div) + **A** (atômicas) + **Zicsr**
- Traps, `mret`/`sret`, timer (CLINT @ `0x11000000`, 1 MHz)
- UART 16550 @ `0x10000000` (TX/RX com fila de teclado)
- SYSCON @ `0x11100000` (poweroff/reboot)
- RAM de 64 MB em `buffer`; DTB no topo da RAM (alinhada em 8 bytes)
- CSRs de debug do mini-rv32ima (`0x136`..`0x139`)

## Arquitetura
| Arquivo | O que é |
|---|---|
| `src/RV32.lua` | CPU RISC-V (busca/decode/execução, CSRs, traps, MMIO) |
| `src/Terminal.lua` | shell do jogo + boot em fatias por frame |
| `src/rom.bin` | kernel Linux (4.263.000 bytes) |
| `src/dtb.bin` | device tree (1.536 bytes) |
| `RobloxUnix.rbxlx` | lugar pronto, com kernel/DTB embutidos |
| `tools/build-place.js` | reconstrói o `.rbxlx` a partir de `src/` |

## Screenshots

![Gameplay do Linux rodando no Roblox](art/gameplay.png)

## Limites
- Sem MMU (o kernel é *nommu*, igual ao original).
- Boot lento por ser emulação em Luau (~0,7-1 M instr/s).
- Saída do terminal é linha a linha (sem TUI).

## Créditos e licença
- Emulador e terminal: **MIT** (veja `LICENSE`).
- Kernel: **Linux 6.1.14** (GPL-2.0), imagem do projeto
  [Linux-On-Scratch](https://github.com/Its-Jakey/Linux-On-Scratch).
- Base de firmware/DTB/CSRs: [mini-rv32ima](https://github.com/cnlohr/riscv_emufun).
Veja `NOTICE`.

Projeto não afiliado à Roblox Corporation.