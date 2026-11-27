@echo off
if not exist bin mkdir bin
nasm -f bin src\phase1.asm -o bin\phase1.com
nasm -f bin src\phase2.asm -o bin\phase2.com
echo Done. Run the .com files from bin\ in DOSBox.