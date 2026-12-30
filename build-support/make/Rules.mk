
LBITS := $(shell getconf LONG_BIT)
MARCH ?= $(LBITS)
PREFIX ?= /usr/local
INSTALL_DIR ?= $(PREFIX)
INSTALL_BIN_DIR ?= $(PREFIX)/bin
INSTALL_LIB_DIR ?= $(PREFIX)/lib
INSTALL_INCLUDE_DIR ?= $(PREFIX)/include
INSTALL_LICENSE_DIR ?= $(PREFIX)/share/licenses/mimalloc
LIBS = $(addsuffix .hdll,fmt ssl ui uv mysql sqlite nipa)
ARCH ?= $(shell uname -m)
HL_COMMIT_SHA ?= $(shell git rev-parse HEAD 2>/dev/null || echo unknown)
HL_COMMIT_NAME ?= $(shell (git log -1 --format=format:%s 2>/dev/null || printf unknown) | od -An -v -tx1 | tr -d ' \n' | sed 's/../\\x&/g')
HL_COMMIT_DATE ?= $(shell git log -1 --format=%cI 2>/dev/null || echo unknown)

CFLAGS = -Wall -O3 -fvisibility=hidden -MMD -MP
CPPFLAGS = -I include -I src/internal
LIBMINTA_LDFLAGS =
LIBMINTA_LDLIBS = -lm -lpthread
USE_LIBMINTA_LDFLAGS =
minta_LDLIBS = -ldl -lm
mysql_LDLIBS = -lm
LIBEXT = so

PCRE_CPPFLAGS = -D PCRE2_CODE_UNIT_WIDTH=16
ifdef WITH_SYSTEM_PCRE2
LIBMINTA_LDLIBS += -lpcre2-16
else
PCRE_CPPFLAGS += -I third_party/pcre -D HAVE_CONFIG_H -D PCRE2_STATIC
PCRE = third_party/pcre/pcre2_auto_possess.o third_party/pcre/pcre2_chartables.o third_party/pcre/pcre2_chkdint.o \
	third_party/pcre/pcre2_compile.o third_party/pcre/pcre2_compile_cgroup.o third_party/pcre/pcre2_compile_class.o \
	third_party/pcre/pcre2_config.o third_party/pcre/pcre2_context.o third_party/pcre/pcre2_convert.o \
	third_party/pcre/pcre2_dfa_match.o third_party/pcre/pcre2_error.o third_party/pcre/pcre2_extuni.o \
	third_party/pcre/pcre2_find_bracket.o third_party/pcre/pcre2_jit_compile.o third_party/pcre/pcre2_maketables.o \
	third_party/pcre/pcre2_match.o third_party/pcre/pcre2_match_data.o third_party/pcre/pcre2_match_next.o \
	third_party/pcre/pcre2_newline.o third_party/pcre/pcre2_ord2utf.o third_party/pcre/pcre2_pattern_info.o \
	third_party/pcre/pcre2_script_run.o third_party/pcre/pcre2_serialize.o third_party/pcre/pcre2_string_utils.o \
	third_party/pcre/pcre2_study.o third_party/pcre/pcre2_substitute.o third_party/pcre/pcre2_substring.o \
	third_party/pcre/pcre2_tables.o third_party/pcre/pcre2_ucd.o third_party/pcre/pcre2_valid_utf.o \
	third_party/pcre/pcre2_xclass.o
endif

RUNTIME = src/gc/gc.o src/profile/trace.o

STD = src/runtime/array.o src/runtime/buffer.o src/runtime/bytes.o src/runtime/cast.o src/runtime/date.o src/runtime/error.o src/runtime/debug.o \
	src/runtime/file.o src/runtime/fun.o src/runtime/maps.o src/runtime/math.o src/runtime/obj.o src/runtime/random.o src/runtime/regexp.o \
	src/runtime/socket.o src/runtime/string.o src/runtime/sys.o src/runtime/types.o src/runtime/ucs2.o src/runtime/thread.o src/runtime/process.o \
	src/runtime/track.o

ifneq (,$(filter aarch64 arm64,$(ARCH)))
HL_JIT_BACKEND_OBJ = src/jit/aarch64/jit_aarch64.o src/jit/aarch64/jit_aarch64_emit.o
else
HL_JIT_BACKEND_OBJ = src/jit/x86_64/jit_x86_64.o
endif

UPDATER_OBJ = src/updater/update.o src/updater/update_util.o src/updater/bael_update.o src/updater/update_core.o src/updater/update_http.o src/updater/update_sha256.o
MINIZIP_OBJ = third_party/minizip-ng/mz_crypt.o third_party/minizip-ng/mz_os.o third_party/minizip-ng/mz_strm.o \
	third_party/minizip-ng/mz_strm_buf.o third_party/minizip-ng/mz_strm_mem.o third_party/minizip-ng/mz_strm_split.o \
	third_party/minizip-ng/mz_strm_zlib.o third_party/minizip-ng/mz_zip.o third_party/minizip-ng/mz_zip_rw.o
ifeq ($(OS),Windows_NT)
MINIZIP_OBJ += third_party/minizip-ng/mz_os_win32.o third_party/minizip-ng/mz_strm_os_win32.o
else
MINIZIP_OBJ += third_party/minizip-ng/mz_os_posix.o third_party/minizip-ng/mz_strm_os_posix.o
$(MINIZIP_OBJ): CPPFLAGS += -D_POSIX_C_SOURCE=200809L -D_DEFAULT_SOURCE
endif
HL_OBJ = src/bytecode/code.o src/jit/jit.o src/jit/jit_emit.o src/jit/jit_regs.o $(HL_JIT_BACKEND_OBJ) src/debug/jit_dump.o src/cli/main.o src/vm/module.o src/vm/reload.o src/debug/debugger.o src/profile/profile.o \
	$(UPDATER_OBJ) $(MINIZIP_OBJ) $(ZLIB_NG_OBJ)
$(UPDATER_OBJ): CPPFLAGS += -I src/updater -I third_party/zlib-ng-compat -I third_party/zlib-ng
$(MINIZIP_OBJ): CPPFLAGS += -I src/updater -I third_party/minizip-ng -I third_party/zlib-ng-compat -I third_party/zlib-ng

FMT_CPPFLAGS = -I third_party/mikktspace -I third_party/minimp3 -I third_party/spng -I third_party/zlib-ng-compat -I third_party/zlib-ng
FMT_CPPFLAGS += -D SPNG_STATIC -D SPNG_DISABLE_OPT -D ZLIB_COMPAT -D NO_FSEEKO -D WITH_ALL_FALLBACKS

FMT = libs/fmt/fmt.o libs/fmt/qoi.o libs/fmt/sha1.o third_party/mikktspace/mikktspace.o libs/fmt/mikkt.o libs/fmt/dxt.o
FMT += third_party/spng/spng.o
ZLIB_NG_OBJ = third_party/zlib-ng/arch/generic/adler32_c.o third_party/zlib-ng/arch/generic/adler32_fold_c.o \
	third_party/zlib-ng/arch/generic/chunkset_c.o third_party/zlib-ng/arch/generic/compare256_c.o \
	third_party/zlib-ng/arch/generic/crc32_braid_c.o third_party/zlib-ng/arch/generic/crc32_fold_c.o \
	third_party/zlib-ng/arch/generic/slide_hash_c.o third_party/zlib-ng/adler32.o third_party/zlib-ng/compress.o \
	third_party/zlib-ng/crc32.o third_party/zlib-ng/crc32_braid_comb.o third_party/zlib-ng/cpu_features.o \
	third_party/zlib-ng/deflate.o third_party/zlib-ng/deflate_fast.o third_party/zlib-ng/deflate_huff.o \
	third_party/zlib-ng/deflate_medium.o third_party/zlib-ng/deflate_quick.o third_party/zlib-ng/deflate_rle.o \
	third_party/zlib-ng/deflate_slow.o third_party/zlib-ng/deflate_stored.o third_party/zlib-ng/functable.o \
	third_party/zlib-ng/gzlib.o third_party/zlib-ng/gzread.o third_party/zlib-ng/gzwrite.o third_party/zlib-ng/infback.o \
	third_party/zlib-ng/inflate.o third_party/zlib-ng/inftrees.o third_party/zlib-ng/insert_string.o \
	third_party/zlib-ng/insert_string_roll.o third_party/zlib-ng/trees.o third_party/zlib-ng/uncompr.o \
	third_party/zlib-ng/zutil.o third_party/zlib-ng/arch/generic/crc32_chorba_c.o
FMT += $(ZLIB_NG_OBJ)
$(ZLIB_NG_OBJ): CPPFLAGS += -I third_party/zlib-ng-compat -I third_party/zlib-ng -D ZLIB_COMPAT -D NO_FSEEKO -D WITH_ALL_FALLBACKS
ifneq ($(OS),Windows_NT)
$(filter third_party/zlib-ng/gz%.o,$(ZLIB_NG_OBJ)): CPPFLAGS += -DZ_HAVE_UNISTD_H
endif

SSL = libs/ssl/ssl.o

ifdef SSL_STATIC
SSL += third_party/mbedtls/library/aes.o third_party/mbedtls/library/aesce.o third_party/mbedtls/library/aesni.o \
	third_party/mbedtls/library/aria.o third_party/mbedtls/library/asn1parse.o third_party/mbedtls/library/asn1write.o \
	third_party/mbedtls/library/base64.o third_party/mbedtls/library/bignum.o third_party/mbedtls/library/bignum_core.o \
	third_party/mbedtls/library/bignum_mod.o third_party/mbedtls/library/bignum_mod_raw.o \
	third_party/mbedtls/library/block_cipher.o third_party/mbedtls/library/camellia.o third_party/mbedtls/library/ccm.o \
	third_party/mbedtls/library/chacha20.o third_party/mbedtls/library/chachapoly.o third_party/mbedtls/library/cipher.o \
	third_party/mbedtls/library/cipher_wrap.o third_party/mbedtls/library/cmac.o third_party/mbedtls/library/constant_time.o \
	third_party/mbedtls/library/ctr_drbg.o third_party/mbedtls/library/debug.o third_party/mbedtls/library/des.o \
	third_party/mbedtls/library/dhm.o third_party/mbedtls/library/ecdh.o third_party/mbedtls/library/ecdsa.o \
	third_party/mbedtls/library/ecjpake.o third_party/mbedtls/library/ecp.o third_party/mbedtls/library/ecp_curves.o \
	third_party/mbedtls/library/ecp_curves_new.o third_party/mbedtls/library/entropy.o third_party/mbedtls/library/entropy_poll.o \
	third_party/mbedtls/library/error.o third_party/mbedtls/library/gcm.o third_party/mbedtls/library/hkdf.o \
	third_party/mbedtls/library/hmac_drbg.o third_party/mbedtls/library/lmots.o third_party/mbedtls/library/lms.o \
	third_party/mbedtls/library/md.o third_party/mbedtls/library/md5.o third_party/mbedtls/library/memory_buffer_alloc.o \
	third_party/mbedtls/library/mps_reader.o third_party/mbedtls/library/mps_trace.o third_party/mbedtls/library/net_sockets.o \
	third_party/mbedtls/library/nist_kw.o third_party/mbedtls/library/oid.o third_party/mbedtls/library/padlock.o \
	third_party/mbedtls/library/pem.o third_party/mbedtls/library/pk.o third_party/mbedtls/library/pk_ecc.o \
	third_party/mbedtls/library/pk_wrap.o third_party/mbedtls/library/pkcs12.o third_party/mbedtls/library/pkcs5.o \
	third_party/mbedtls/library/pkcs7.o third_party/mbedtls/library/pkparse.o third_party/mbedtls/library/pkwrite.o \
	third_party/mbedtls/library/platform.o third_party/mbedtls/library/platform_util.o third_party/mbedtls/library/poly1305.o \
	third_party/mbedtls/library/psa_crypto.o third_party/mbedtls/library/psa_crypto_aead.o third_party/mbedtls/library/psa_crypto_cipher.o \
	third_party/mbedtls/library/psa_crypto_client.o third_party/mbedtls/library/psa_crypto_driver_wrappers_no_static.o \
	third_party/mbedtls/library/psa_crypto_ecp.o third_party/mbedtls/library/psa_crypto_ffdh.o \
	third_party/mbedtls/library/psa_crypto_hash.o third_party/mbedtls/library/psa_crypto_mac.o \
	third_party/mbedtls/library/psa_crypto_pake.o third_party/mbedtls/library/psa_crypto_rsa.o \
	third_party/mbedtls/library/psa_crypto_se.o third_party/mbedtls/library/psa_crypto_slot_management.o \
	third_party/mbedtls/library/psa_crypto_random.o third_party/mbedtls/library/psa_crypto_storage.o third_party/mbedtls/library/psa_its_file.o \
	third_party/mbedtls/library/psa_util.o third_party/mbedtls/library/ripemd160.o third_party/mbedtls/library/rsa.o \
	third_party/mbedtls/library/rsa_alt_helpers.o third_party/mbedtls/library/sha1.o third_party/mbedtls/library/sha256.o \
	third_party/mbedtls/library/sha3.o third_party/mbedtls/library/sha512.o third_party/mbedtls/library/ssl_cache.o \
	third_party/mbedtls/library/ssl_ciphersuites.o third_party/mbedtls/library/ssl_client.o third_party/mbedtls/library/ssl_cookie.o \
	third_party/mbedtls/library/ssl_debug_helpers_generated.o third_party/mbedtls/library/ssl_msg.o \
	third_party/mbedtls/library/ssl_ticket.o third_party/mbedtls/library/ssl_tls.o third_party/mbedtls/library/ssl_tls12_client.o \
	third_party/mbedtls/library/ssl_tls12_server.o third_party/mbedtls/library/ssl_tls13_client.o \
	third_party/mbedtls/library/ssl_tls13_generic.o third_party/mbedtls/library/ssl_tls13_keys.o \
	third_party/mbedtls/library/ssl_tls13_server.o third_party/mbedtls/library/threading.o third_party/mbedtls/library/timing.o \
	third_party/mbedtls/library/version.o third_party/mbedtls/library/version_features.o third_party/mbedtls/library/x509.o \
	third_party/mbedtls/library/x509_create.o third_party/mbedtls/library/x509_crl.o third_party/mbedtls/library/x509_crt.o \
	third_party/mbedtls/library/x509_csr.o third_party/mbedtls/library/x509write.o third_party/mbedtls/library/x509write_crt.o \
	third_party/mbedtls/library/x509write_csr.o
SSL_CPPFLAGS = -I libs/ssl -I third_party/mbedtls/include -D MBEDTLS_USER_CONFIG_FILE=\"mbedtls_user_config.h\"
else
ssl_LDLIBS = -lmbedtls -lmbedx509 -lmbedcrypto
endif

UV = libs/uv/uv.o

UI = libs/ui/ui_stub.o

MYSQL = libs/mysql/socket.o libs/mysql/sha1.o libs/mysql/my_proto.o libs/mysql/my_api.o libs/mysql/mysql.o

SQLITE = libs/sqlite/sqlite.o

NIPA = libs/nipa/mikkt.o libs/nipa/meshoptimizer.o libs/nipa/vhacd.o libs/nipa/renderdoc.o
NIPA += third_party/mikktspace/mikktspace.o
NIPA += third_party/meshoptimizer/allocator.o third_party/meshoptimizer/clusterizer.o \
	third_party/meshoptimizer/indexanalyzer.o third_party/meshoptimizer/indexcodec.o \
	third_party/meshoptimizer/indexgenerator.o third_party/meshoptimizer/meshletcodec.o \
	third_party/meshoptimizer/meshletutils.o third_party/meshoptimizer/opacitymap.o \
	third_party/meshoptimizer/overdrawoptimizer.o third_party/meshoptimizer/partition.o \
	third_party/meshoptimizer/quantization.o third_party/meshoptimizer/rasterizer.o third_party/meshoptimizer/remesher.o \
	third_party/meshoptimizer/simplifier.o third_party/meshoptimizer/spatialorder.o \
	third_party/meshoptimizer/stripifier.o third_party/meshoptimizer/tangentspace.o \
	third_party/meshoptimizer/vcacheoptimizer.o third_party/meshoptimizer/vertexcodec.o \
	third_party/meshoptimizer/vertexfilter.o third_party/meshoptimizer/vfetchoptimizer.o
NIPA_CPPFLAGS = -I third_party/mikktspace -I third_party/meshoptimizer -I third_party/vhacd -I third_party/renderdoc

LIB = ${PCRE} ${RUNTIME} ${STD}

BOOT = src/_main.o

UNAME := $(shell uname)

# Cygwin / mingw
ifeq ($(OS),Windows_NT)

EXE_SUFFIX = .exe
LIBEXT = dll
RELEASE_NAME=win

ifeq ($(MARCH),32)
CFLAGS += -msse2 -mfpmath=sse
CC=i686-pc-cygwin-gcc
endif

ifneq (, $(findstring MINGW64, $(UNAME)))
CFLAGS += -municode
LIBMINTA_LDLIBS += -lws2_32 -lwsock32
minta_LDLIBS = -lm
minta_LDLIBS += -lwinhttp
hlc_LDLIBS = -ldbghelp
ssl_LDLIBS += -lcrypt32 -lbcrypt -lws2_32
mysql_LDLIBS += -lws2_32 -lwsock32
endif

else ifeq ($(UNAME),Darwin)

# Mac
LIBEXT=dylib

BREW_PREFIX := $(shell brew --prefix)
CFLAGS += -arch $(ARCH)
CPPFLAGS += -I third_party -I $(BREW_PREFIX)/include
$(MINIZIP_OBJ): CPPFLAGS += -D_DARWIN_C_SOURCE

ifdef OSX_SDK
ISYSROOT = $(shell xcrun --sdk macosx$(OSX_SDK) --show-sdk-path)
CFLAGS += -isysroot $(ISYSROOT)
endif

LDFLAGS += -L$(BREW_PREFIX)/lib
ssl_LDLIBS += -framework Security -framework CoreFoundation
RELEASE_NAME = osx

# Mac native debug
ifneq ($(ARCH),arm64)
HL_DEBUG = third_party/mdbg/mdbg.o third_party/mdbg/mach_excServer.o third_party/mdbg/mach_excUser.o
LIB += ${HL_DEBUG}
endif

minta_LDLIBS += -lcurl
LIBMINTA_LDFLAGS += -install_name @rpath/libminta.dylib
USE_LIBMINTA_LDFLAGS = -rpath @executable_path -rpath $(INSTALL_LIB_DIR)
HDLL_LDFLAGS += -install_name @rpath/$@
else

# Linux
minta_LDLIBS += -lcurl
ifeq (,$(filter aarch64 arm64,$(ARCH)))
CFLAGS += -m$(MARCH)
endif
CFLAGS += -fPIC -pthread -fno-omit-frame-pointer
LDFLAGS += -Wl,--no-undefined
USE_LIBMINTA_LDFLAGS = -Wl,-rpath,.:'$$ORIGIN':$(INSTALL_LIB_DIR)

ifeq ($(MARCH),32)
CFLAGS += -msse2 -mfpmath=sse
CPPFLAGS += -I /usr/include/i386-linux-gnu
fmt_LDFLAGS = -L/opt/libjpeg-turbo/lib
else
fmt_LDFLAGS = -L/opt/libjpeg-turbo/lib64
endif

RELEASE_NAME = linux

endif

ifdef DEBUG
CFLAGS += -g
endif

C23_FLAG := $(shell for flag in -std=c23 -std=c2x; do printf '%s\n' 'int main(void) { void *p = nullptr; return p != nullptr; }' | $(CC) $$flag -Werror -x c -fsyntax-only - >/dev/null 2>&1 && { echo $$flag; break; }; done)
ifeq ($(C23_FLAG),)
$(error MintaVM and HLC require a C23 compiler with nullptr support ($(CC)))
endif
override CFLAGS := $(filter-out -std=%,$(CFLAGS)) $(C23_FLAG)

LDFLAGS += $(CFLAGS)

# Keep Make offline unless the caller supplies the pinned mimalloc source.
MINTA_ALLOCATOR ?= auto
MINTA_MIMALLOC_SOURCE ?=
ifneq ($(words $(MINTA_ALLOCATOR)),1)
$(error MINTA_ALLOCATOR must be auto, mimalloc or system)
endif
ifeq ($(filter $(MINTA_ALLOCATOR),auto mimalloc system),)
$(error MINTA_ALLOCATOR must be auto, mimalloc or system)
endif
MINTA_MIMALLOC_ENABLED :=
ifeq ($(UNAME),Linux)
ifneq (,$(filter x86_64 aarch64 arm64,$(ARCH)))
ifeq ($(MARCH),64)
ifeq ($(MINTA_ALLOCATOR),mimalloc)
MINTA_MIMALLOC_ENABLED := 1
else ifeq ($(MINTA_ALLOCATOR),auto)
ifneq ($(wildcard $(MINTA_MIMALLOC_SOURCE)/src/static.c),)
MINTA_MIMALLOC_ENABLED := 1
endif
endif
endif
endif
endif
ifeq ($(MINTA_ALLOCATOR),mimalloc)
ifeq ($(MINTA_MIMALLOC_ENABLED),)
$(error mimalloc Make builds require Linux x64/arm64; use MINTA_ALLOCATOR=system)
endif
endif
ifneq ($(MINTA_MIMALLOC_ENABLED),)
ifeq ($(wildcard $(MINTA_MIMALLOC_SOURCE)/src/static.c),)
$(error set MINTA_MIMALLOC_SOURCE to extracted mimalloc 3.7.3 sources)
endif
src/gc/gc.o: CPPFLAGS += -DMINTA_USE_MIMALLOC -I$(MINTA_MIMALLOC_SOURCE)/include
# Compile the documented standalone source without CRT overrides.
build-mimalloc/mimalloc.o: $(MINTA_MIMALLOC_SOURCE)/src/static.c
	mkdir -p build-mimalloc
	$(CC) $(filter-out -std=%,$(CFLAGS)) -std=gnu11 -I$(MINTA_MIMALLOC_SOURCE)/include -c $< -o $@
LIB += build-mimalloc/mimalloc.o
LIBMINTA_LDLIBS += -ldl
endif

LIBMINTA = libminta.$(LIBEXT)
HL = minta$(EXE_SUFFIX)
MINTA_COMPAT_COMMAND = hl$(EXE_SUFFIX)
HLC = hlc$(EXE_SUFFIX)


ifeq ($(OS),Windows_NT)
MINTA_COMPAT = libhl.dll
else ifeq ($(UNAME),Darwin)
MINTA_COMPAT = libhl.dylib libhl.1.dylib libhl.2.dylib
else
MINTA_COMPAT = libhl.so libhl.so.1 libhl.so.2
endif

all: $(LIBMINTA) $(MINTA_COMPAT) libs $(HL) $(MINTA_COMPAT_COMMAND)

ZLIB_NG_SOURCES = $(ZLIB_NG_OBJ:.o=.c)
MINIZIP_SOURCES = $(MINIZIP_OBJ:.o=.c)
MISSING_ZLIB_NG_SOURCES := $(filter-out $(wildcard $(ZLIB_NG_SOURCES)),$(ZLIB_NG_SOURCES))
MISSING_MINIZIP_SOURCES := $(filter-out $(wildcard $(MINIZIP_SOURCES)),$(MINIZIP_SOURCES))
MISSING_ARCHIVE_SOURCES := $(MISSING_ZLIB_NG_SOURCES) $(MISSING_MINIZIP_SOURCES)

ifneq ($(strip $(MISSING_ARCHIVE_SOURCES)),)
$(MISSING_ARCHIVE_SOURCES): | archive-sources
	@test -f $@

$(UPDATER_OBJ) $(MINIZIP_OBJ): | archive-sources

ifneq ($(MISSING_ZLIB_NG_SOURCES),)
$(FMT): | archive-sources
endif

.PHONY: archive-sources
archive-sources:
	cmake -S build-support/cmake/archive-sources -B build-archive-sources
endif

ifeq ($(OS),Windows_NT)
OBJDUMP ?= objdump

libhl.def: $(LIBMINTA)
	printf 'LIBRARY libhl\nEXPORTS\n' > $@
	$(OBJDUMP) -p $< | awk '/^[ 	]*\[[ 	]*[0-9]+\][ 	]+[A-Za-z_]/ { printf "    %s=libminta.%s\n", $$NF, $$NF }' >> $@

libhl.dll: libhl.def
	$(CC) -shared -nostdlib -Wl,--entry,0 -Wl,--out-implib,libhl.dll.a $< -o $@
else
$(MINTA_COMPAT): $(LIBMINTA)
	ln -sf $(LIBMINTA) $@
endif


$(MINTA_COMPAT_COMMAND): $(HL)
ifeq ($(OS),Windows_NT)
	cp $< $@
else
	ln -sf $(HL) $@
endif

install:
	$(UNAME)==Darwin && ${MAKE} uninstall
	mkdir -p $(INSTALL_BIN_DIR)
	cp -P $(HL) $(MINTA_COMPAT_COMMAND) $(INSTALL_BIN_DIR)
	mkdir -p $(INSTALL_LIB_DIR)
	cp $(LIBS) $(INSTALL_LIB_DIR)
	cp -P $(LIBMINTA) $(MINTA_COMPAT) $(wildcard libhl.dll.a) $(INSTALL_LIB_DIR)
	mkdir -p $(INSTALL_INCLUDE_DIR)
	cp include/hl.h include/hl_ffi.h include/hlc.h include/hlc_main.c $(INSTALL_INCLUDE_DIR)
ifneq ($(MINTA_MIMALLOC_ENABLED),)
	mkdir -p $(INSTALL_LICENSE_DIR)
	cp "$(MINTA_MIMALLOC_SOURCE)/LICENSE" $(INSTALL_LICENSE_DIR)/LICENSE
endif

uninstall:
	rm -f $(INSTALL_BIN_DIR)/$(HL) $(INSTALL_BIN_DIR)/$(MINTA_COMPAT_COMMAND) $(INSTALL_LIB_DIR)/$(LIBMINTA) $(addprefix $(INSTALL_LIB_DIR)/,$(MINTA_COMPAT)) $(addprefix $(INSTALL_LIB_DIR)/,$(LIBS))
	rm -f $(INSTALL_INCLUDE_DIR)/hl.h $(INSTALL_INCLUDE_DIR)/hl_ffi.h $(INSTALL_INCLUDE_DIR)/hlc.h $(INSTALL_INCLUDE_DIR)/hlc_main.c

libs: $(LIBS)

src/runtime/regexp.o $(PCRE): CPPFLAGS += $(PCRE_CPPFLAGS)
$(LIB): CPPFLAGS += -D LIBMINTA_EXPORTS
$(LIBMINTA): $(LIB)
	$(CC) $(LDFLAGS) $(LIBMINTA_LDFLAGS) -shared $^ $(LIBMINTA_LDLIBS) -o $@

$(HL): $(HL_OBJ) $(LIBMINTA)
$(HLC): $(BOOT) $(LIBMINTA)
src/cli/main.o src/cli/update_main.o: CPPFLAGS += -DHL_COMMIT_SHA='"$(HL_COMMIT_SHA)"'
src/cli/main.o: CPPFLAGS += -DHL_COMMIT_NAME='"$(HL_COMMIT_NAME)"'
src/cli/main.o: CPPFLAGS += -DHL_COMMIT_DATE='"$(HL_COMMIT_DATE)"'
$(HL) $(HLC):
	$(CC) $(LDFLAGS) $(USE_LIBMINTA_LDFLAGS) $^ $($@_LDLIBS) -o $@

%.hdll: HDLL_LINK = $(CC) $(LDFLAGS)
%.hdll:
	$(HDLL_LINK) $(USE_LIBMINTA_LDFLAGS) $(HDLL_LDFLAGS) $($*_LDFLAGS) -shared $^ $($*_LDLIBS) -o $@

$(FMT): CPPFLAGS += $(FMT_CPPFLAGS)
fmt_LDLIBS = -lz -lturbojpeg -lvorbisfile -lm
fmt.hdll: $(FMT) $(LIBMINTA)

$(SSL): CPPFLAGS += $(SSL_CPPFLAGS)
# force rebuild ssl.o in case we mix SSL_STATIC with normal build
.PHONY: libs/ssl/ssl.o
libs/ssl/ssl.o: libs/ssl/ssl.c
	$(CC) $(CFLAGS) $(CPPFLAGS) -c -o $@ $<
ssl.hdll: $(SSL) $(LIBMINTA)

ui.hdll: $(UI) $(LIBMINTA)

uv_LDLIBS = -luv
uv.hdll: $(UV) $(LIBMINTA)

mysql.hdll: $(MYSQL) $(LIBMINTA)

sqlite_LDLIBS = -lsqlite3
sqlite.hdll: $(SQLITE) $(LIBMINTA)

CXXFLAGS:=$(filter-out -std=%,$(CFLAGS)) -std=c++11

$(NIPA): CPPFLAGS += $(NIPA_CPPFLAGS)
nipa_LDLIBS = -ldl
nipa.hdll: HDLL_LINK = $(CXX) $(LDFLAGS)
nipa.hdll: $(NIPA) $(LIBMINTA)

release: release_prepare release_$(RELEASE_NAME)

release_haxelib:
	${MAKE} HLIB=minta release_haxelib_package

ifeq ($(HLIB),minta)
HLDIR=integrations/haxe
HLPACK=templates hlmem hlprof memory.hxml profiler.hxml Run.hx
else
HLDIR=libs/$(HLIB)
HLPACK=$(HLIB) src include cmake CMakeLists.txt *.h *.c
endif

release_haxelib_package:
	rm -rf $(HLIB)_release
	mkdir $(HLIB)_release
	(cd $(HLDIR) && cp -R $(HLPACK) haxelib.json $(CURDIR)/$(HLIB)_release | true)
	zip -r $(HLIB).zip $(HLIB)_release
	haxelib submit $(HLIB).zip
	rm -rf $(HLIB)_release

PACKAGE_NAME = $(eval PACKAGE_NAME := minta-$(shell ./$(HL) --version)-$(RELEASE_NAME))$(PACKAGE_NAME)

release_prepare:
	rm -rf $(PACKAGE_NAME)
	mkdir $(PACKAGE_NAME)
	mkdir $(PACKAGE_NAME)/include
	cp include/hl.h include/hl_ffi.h include/hlc.h include/hlc_main.c $(PACKAGE_NAME)/include
ifneq ($(MINTA_MIMALLOC_ENABLED),)
	mkdir -p $(PACKAGE_NAME)/share/licenses/mimalloc
	cp "$(MINTA_MIMALLOC_SOURCE)/LICENSE" $(PACKAGE_NAME)/share/licenses/mimalloc/LICENSE
endif

release_win:
	cp -P $(HL) $(MINTA_COMPAT_COMMAND) $(LIBMINTA) $(MINTA_COMPAT) $(wildcard libminta.dll.a libhl.dll.a $(LIBS)) $(PACKAGE_NAME)
	7z a -spf -y -mx9 -bt $(PACKAGE_NAME).zip $(PACKAGE_NAME)
	rm -rf $(PACKAGE_NAME)

release_linux release_osx:
	cp -P $(HL) $(MINTA_COMPAT_COMMAND) $(LIBMINTA) $(MINTA_COMPAT) $(wildcard $(LIBS)) $(PACKAGE_NAME)
	tar -cvzf $(PACKAGE_NAME).tar.gz $(PACKAGE_NAME)
	rm -rf $(PACKAGE_NAME)

codesign_osx:
	sudo security delete-identity -c minta-cert || echo
	echo "[req]\ndistinguished_name=codesign_dn\n[codesign_dn]\ncommonName=minta-cert\n[v3_req]\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning" > openssl.cnf
	openssl req -x509 -newkey rsa:4096 -keyout key.pem -nodes -days 365 -subj '/CN=minta-cert' -outform der -out cert.cer -extensions v3_req -config openssl.cnf
	sudo security add-trusted-cert -d -k /Library/Keychains/System.keychain cert.cer
	sudo security import key.pem -k /Library/Keychains/System.keychain -A
	codesign --entitlements build-support/macos/entitlements.xml -fs minta-cert $(HL)
	rm key.pem cert.cer openssl.cnf

# restrict built in rules to only handle cpp, c and o files
.SUFFIXES:
.SUFFIXES: .cpp .c .o

ALL_OBJS = ${STD} ${BOOT} ${RUNTIME} ${PCRE} ${HL_OBJ} ${FMT} ${SDL} ${SSL} ${UI} ${UV} ${MYSQL} ${SQLITE} ${NIPA} ${HL_DEBUG}
DEPS = $(ALL_OBJS:.o=.d) build-mimalloc/mimalloc.d

clean_o:
	rm -f build-mimalloc/mimalloc.o build-mimalloc/mimalloc.d
	rm -f ${STD} ${BOOT} ${RUNTIME} ${PCRE} ${HL_OBJ} ${FMT} ${SSL} ${UI} ${UV} ${MYSQL} ${SQLITE} ${NIPA} ${HL_DEBUG} ${ALL_OBJS} ${DEPS}

clean: clean_o
	rm -f $(HL) $(MINTA_COMPAT_COMMAND) $(HLC) $(LIBMINTA) $(MINTA_COMPAT) libhl.def libhl.dll.a $(LIBS)

.PHONY: libs release

-include $(DEPS)
