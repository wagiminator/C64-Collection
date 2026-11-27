# ===================================================================================
# Project Makefile
# ===================================================================================
# Project:  C64 USB Mouse - Test Program for the C64
# Author:   Stefan Wagner
# Year:     2023
# URL:      https://github.com/wagiminator
# ===================================================================================
# Install toolchain:
#   sudo apt install 64tass vice
#
# Type "make all" in the command line to build mousetest.prg and mousetest.d64.
# ===================================================================================

TARGET = mousetest

.PHONY: help all prg d64 clean

help:
	@echo "Use the following commands:"
	@echo "make all     build $(TARGET).prg and $(TARGET).d64"
	@echo "make prg     build $(TARGET).prg"
	@echo "make d64     build $(TARGET).d64 (needs c1541 from VICE)"
	@echo "make clean   remove all build files"

all: prg d64

prg:
	@echo "Building $(TARGET).prg ..."
	@64tass --cbm-prg -a -q $(TARGET).asm -o $(TARGET).prg

d64: prg
	@echo "Building $(TARGET).d64 ..."
	@rm -f $(TARGET).d64
	@c1541 -format "mousetest,23" d64 $(TARGET).d64 -write $(TARGET).prg $(TARGET) > /dev/null

clean:
	@echo "Cleaning all up ..."
	@rm -f $(TARGET).prg $(TARGET).d64
