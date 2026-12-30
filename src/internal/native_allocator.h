#ifndef MINTA_NATIVE_ALLOCATOR_H
#define MINTA_NATIVE_ALLOCATOR_H

#include <stdlib.h>

#ifdef MINTA_USE_MIMALLOC
#include <mimalloc.h>
#define minta_native_malloc mi_malloc
#define minta_native_calloc mi_calloc
#define minta_native_realloc mi_realloc
#define minta_native_free mi_free
#else
#define minta_native_malloc malloc
#define minta_native_calloc calloc
#define minta_native_realloc realloc
#define minta_native_free free
#endif

#endif
