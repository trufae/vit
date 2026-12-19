# Keep the platform-specific compiler and linker flags in the main Makefile.
.PHONY: all run demo canvas rgb run-demo run-canvas run-rgb

all:
	@$(MAKE) -C .. examples

run:
	@$(MAKE) -s -C .. run-examples

demo canvas rgb:
	@$(MAKE) -s -C .. run-$@

run-demo run-canvas run-rgb:
	@$(MAKE) -s -C .. $@
