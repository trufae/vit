V ?= v
BUILD_DIR ?= build
PREFIX ?= /usr/local
DEST = $(DESTDIR)$(PREFIX)
VERSION = $(shell sed -n "s/^[[:space:]]*version: '\([^']*\)'.*/\1/p" v.mod)

PC_RPATH = -Wl,-rpath,$${libdir}
ifeq ($(OS),Windows_NT)
ifeq ($(origin CC),default)
CC = gcc
endif
LIB = vit.dll
PC_RPATH =
EXE = .exe
LIBFLAGS = -Wl,--exclude-all-symbols,--out-implib,"$(abspath $(BUILD_DIR))/libvit.dll.a"
else ifeq ($(shell uname -s),Darwin)
LIB = libvit.dylib
LIBFLAGS = -Wl,-install_name,@rpath/$(LIB) -Wl,-exported_symbol,_vit_*
RPATH = -Wl,-rpath,@loader_path
else
LIB = libvit.so
# VIT runs on the main thread. Leave suspension signals to threaded libraries.
GCFLAGS = -prod -d no_gc_threads
LIBFLAGS = -Wl,-soname,$(LIB),--version-script="$(abspath bindings/c/vit.map)"
RPATH = -Wl,-rpath,'$$ORIGIN'
endif

.PHONY: all lib shared test test-lib test-shared install install-lib clean
all lib shared: $(BUILD_DIR)/$(LIB)

$(BUILD_DIR)/$(LIB): $(filter-out %_test.v,$(wildcard *.v bindings/c/*)) v.mod Makefile
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -cc "$(CC)" -d no_segfault_handler $(GCFLAGS) -ldflags '$(LIBFLAGS)' -shared -o "$@" bindings/c

$(BUILD_DIR)/vit-c-smoke$(EXE): tests/smoke.c include/vit.h $(BUILD_DIR)/$(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c99 -Wall -Wextra -Werror -Iinclude "$<" \
		$(LDFLAGS) -L"$(BUILD_DIR)" -lvit $(RPATH) $(LDLIBS) -o "$@"

test-lib test-shared: $(BUILD_DIR)/vit-c-smoke$(EXE)
	"$<"

test: test-lib
	$(V) test .

PYTHON ?= python3
.PHONY: compare
compare:
	$(PYTHON) bench/compare.py --v "$(V)" --out "$(BUILD_DIR)/compare" $(COMPAREFLAGS)

install install-lib: $(BUILD_DIR)/$(LIB)
	install -d "$(DEST)/include" "$(DEST)/lib/pkgconfig"
	install -m 644 include/vit.h "$(DEST)/include"
	sed -e 's|@version@|$(VERSION)|' -e 's|@rpath@|$(PC_RPATH)|' vit.pc.in > "$(DEST)/lib/pkgconfig/vit.pc"
ifeq ($(OS),Windows_NT)
	install -d "$(DEST)/bin"
	install -m 755 "$<" "$(DEST)/bin"
	install -m 644 "$(BUILD_DIR)/libvit.dll.a" "$(DEST)/lib"
else
	install -m 755 "$<" "$(DEST)/lib"
endif

clean:
	rm -rf "$(BUILD_DIR)"
