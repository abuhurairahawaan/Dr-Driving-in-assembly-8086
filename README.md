# Dr. Driving Lite (8086)
First-person and third person driving game in 8086 assembly (NASM, VGA mode 13h).

## Team
- Abu Hurairah Awan
- Hafiz Ismail Nadeem

## Build and run
nasm -f bin src/phase2.asm -o bin/phase2.com
Run the .com in DOSBox (set cycles=max).

## Controls
Up = accelerate, Space = brake, Left/Right = change lane, Down = reverse (when stopped), Esc = quit

## Status
- [x] Phase 1 - static screen
- [x] Phase 2 - highway level
- [ ] Phase 3 - menu and parking
