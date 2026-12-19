V ?= v
CFABRIC ?= cfabric
BUILD_DIR ?= build
CFABRIC_DIR = $(BUILD_DIR)/cfabric
PREFIX ?= /usr/local
DEST = $(DESTDIR)$(PREFIX)
VERSION = $(shell sed -n "s/^[[:space:]]*version: '\([^']*\)'.*/\1/p" v.mod)
V_SOURCES = $(filter-out %_test.v,$(wildcard *.v)) v.mod Makefile
LIB_SOURCES = $(V_SOURCES) $(wildcard bindings/c/*)

PC_RPATH = -Wl,-rpath,$${libdir}
ifeq ($(OS),Windows_NT)
ifeq ($(origin CC),default)
CC = gcc
endif
LIB = vit.dll
PC_RPATH =
EXE = .exe
LIBFLAGS = -Wl,--exclude-all-symbols,--out-implib,"$(abspath $(@D))/libvit.dll.a"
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

.PHONY: all lib shared cfabric test test-lib test-shared test-cfabric install install-lib clean
all lib shared: $(BUILD_DIR)/$(LIB)

$(BUILD_DIR)/$(LIB): $(LIB_SOURCES)
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -cc "$(CC)" -d no_segfault_handler $(GCFLAGS) -ldflags '$(LIBFLAGS)' -shared -o "$@" bindings/c

$(BUILD_DIR)/demo$(EXE): examples/demo.c
$(BUILD_DIR)/vit-c-smoke$(EXE): tests/smoke.c
$(BUILD_DIR)/demo$(EXE) $(BUILD_DIR)/vit-c-smoke$(EXE): include/vit.h $(BUILD_DIR)/$(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c99 -Wall -Wextra -Werror -Iinclude "$(filter %.c,$^)" \
		$(LDFLAGS) -L"$(BUILD_DIR)" -lvit $(RPATH) $(LDLIBS) -o "$@"

.PHONY: examples run-examples run-demo run-canvas run-rgb
examples: $(BUILD_DIR)/demo$(EXE) $(BUILD_DIR)/canvas$(EXE) $(BUILD_DIR)/rgb$(EXE)

$(BUILD_DIR)/canvas$(EXE) $(BUILD_DIR)/rgb$(EXE): $(BUILD_DIR)/%$(EXE): examples/%.v $(V_SOURCES)
	@mkdir -p "$(@D)"
	$(V) $(VFLAGS) -o "$@" "$<"

run-examples: examples
	@"$(BUILD_DIR)/demo$(EXE)"
	@"$(BUILD_DIR)/canvas$(EXE)"
	@"$(BUILD_DIR)/rgb$(EXE)"

run-demo run-canvas run-rgb: run-%: $(BUILD_DIR)/%$(EXE)
	@"$<"

test-lib test-shared: $(BUILD_DIR)/vit-c-smoke$(EXE)
	"$<"

test: test-lib
	$(V) test .

PYTHON ?= python3
.PHONY: compare
compare:
	$(PYTHON) bench/compare.py --v "$(V)" --out "$(BUILD_DIR)/compare" $(COMPAREFLAGS)

cfabric: $(CFABRIC_DIR)/$(LIB) $(CFABRIC_DIR)/vit-c-smoke$(EXE) \
	$(CFABRIC_DIR)/demo$(EXE) $(CFABRIC_DIR)/rgb$(EXE) $(CFABRIC_DIR)/canvas$(EXE)

$(CFABRIC_DIR)/$(LIB): $(LIB_SOURCES)
	@mkdir -p "$(@D)"
	$(CFABRIC) $(CFABRICFLAGS) -shared -o "$@" bindings/c $(LIBFLAGS)

$(CFABRIC_DIR)/%$(EXE): examples/%.v $(V_SOURCES)
	@mkdir -p "$(@D)"
	$(CFABRIC) $(CFABRICFLAGS) --exe -o "$@" "$<"

$(CFABRIC_DIR)/demo$(EXE): examples/demo.c
$(CFABRIC_DIR)/vit-c-smoke$(EXE): tests/smoke.c
$(CFABRIC_DIR)/demo$(EXE) $(CFABRIC_DIR)/vit-c-smoke$(EXE): include/vit.h $(CFABRIC_DIR)/$(LIB)
	$(CFABRIC) $(CFABRICFLAGS) --exe -o "$@" -Iinclude "$(filter %.c,$^)" -L"$(@D)" -lvit $(RPATH)

test-cfabric: cfabric
	"$(CFABRIC_DIR)/vit-c-smoke$(EXE)"
	@for test in *_test.v; do $(CFABRIC) $(CFABRICFLAGS) "$$test" || exit 1; done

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
