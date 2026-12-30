/*
 * Rattus OS — Optimal ZX0 + x86 E8 BCJ Compressor & Bit-Exact Verifier
 * Matches the ~135-byte 64-bit ZX0 + BCJ stub in boot/stage2.asm bit-for-bit.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_OFFSET 32640
#define INITIAL_OFFSET 1

typedef struct Block {
    struct Block *chain;
    struct Block *ghost_chain;
    int bits;
    int index;
    int offset;
    int refs;
} Block;

static Block *ghost_root = NULL;
static Block *dead_array = NULL;
static int dead_array_size = 0;

static Block *allocate_block(int bits, int index, int offset, Block *chain) {
    Block *ptr;
    if (ghost_root) {
        ptr = ghost_root;
        ghost_root = ptr->ghost_chain;
        if (ptr->chain) {
            if (!--ptr->chain->refs) {
                ptr->chain->ghost_chain = ghost_root;
                ghost_root = ptr->chain;
            }
        }
    } else {
        if (!dead_array_size) {
            dead_array = (Block *)malloc(65536 * sizeof(Block));
            if (!dead_array) { fprintf(stderr, "OOM\n"); exit(1); }
            dead_array_size = 65536;
        }
        ptr = &dead_array[--dead_array_size];
    }
    ptr->bits = bits;
    ptr->index = index;
    ptr->offset = offset;
    if (chain) chain->refs++;
    ptr->chain = chain;
    ptr->refs = 0;
    return ptr;
}

static void assign_block(Block **ptr, Block *chain) {
    chain->refs++;
    if (*ptr) {
        if (!--(*ptr)->refs) {
            (*ptr)->ghost_chain = ghost_root;
            ghost_root = *ptr;
        }
    }
    *ptr = chain;
}

static int elias_bits(int value) {
    int bits = 1;
    while (value > 1) {
        bits += 2;
        value >>= 1;
    }
    return bits;
}

/* 100% mathematically bijective x86 E8 CALL relative<->absolute filter */
static void bcj_encode(uint8_t *buf, int n) {
    for (int i = 0; i + 5 <= n; ) {
        if (buf[i] == 0xE8) {
            uint32_t rel = (uint32_t)buf[i+1] | ((uint32_t)buf[i+2] << 8) |
                           ((uint32_t)buf[i+3] << 16) | ((uint32_t)buf[i+4] << 24);
            uint32_t abs_off = rel + (uint32_t)(i + 5);
            buf[i+1] = (uint8_t)abs_off;
            buf[i+2] = (uint8_t)(abs_off >> 8);
            buf[i+3] = (uint8_t)(abs_off >> 16);
            buf[i+4] = (uint8_t)(abs_off >> 24);
            i += 5;
            continue;
        }
        i++;
    }
}

static void bcj_decode(uint8_t *buf, int n) {
    for (int i = 0; i + 5 <= n; ) {
        if (buf[i] == 0xE8) {
            uint32_t abs_off = (uint32_t)buf[i+1] | ((uint32_t)buf[i+2] << 8) |
                               ((uint32_t)buf[i+3] << 16) | ((uint32_t)buf[i+4] << 24);
            uint32_t rel = abs_off - (uint32_t)(i + 5);
            buf[i+1] = (uint8_t)rel;
            buf[i+2] = (uint8_t)(rel >> 8);
            buf[i+3] = (uint8_t)(rel >> 16);
            buf[i+4] = (uint8_t)(rel >> 24);
            i += 5;
            continue;
        }
        i++;
    }
}

static Block *optimize(const uint8_t *input, int input_size) {
    int max_off = input_size - 1 < MAX_OFFSET ? input_size - 1 : MAX_OFFSET;
    if (max_off < 1) max_off = 1;

    Block **last_literal = (Block **)calloc((size_t)max_off + 1, sizeof(Block *));
    Block **last_match   = (Block **)calloc((size_t)max_off + 1, sizeof(Block *));
    Block **optimal      = (Block **)calloc((size_t)input_size + 1, sizeof(Block *));
    int *match_length    = (int *)calloc((size_t)max_off + 1, sizeof(int));
    int *best_length     = (int *)calloc((size_t)input_size + 1, sizeof(int));

    if (!last_literal || !last_match || !optimal || !match_length || !best_length) {
        fprintf(stderr, "OOM\n");
        exit(1);
    }

    if (input_size > 2) best_length[2] = 2;
    assign_block(&last_match[INITIAL_OFFSET], allocate_block(-1, -1, INITIAL_OFFSET, NULL));

    for (int index = 0; index < input_size; index++) {
        int best_length_size = 2;
        int max_offset = index < max_off ? index : max_off;

        for (int offset = 1; offset <= max_offset; offset++) {
            if (index > 0 && input[index] == input[index - offset]) {
                if (last_literal[offset]) {
                    int length = index - last_literal[offset]->index;
                    int bits = last_literal[offset]->bits + 1 + elias_bits(length);
                    assign_block(&last_match[offset], allocate_block(bits, index, offset, last_literal[offset]));
                    if (!optimal[index] || optimal[index]->bits > bits)
                        assign_block(&optimal[index], last_match[offset]);
                }
                if (++match_length[offset] > 1) {
                    if (best_length_size < match_length[offset]) {
                        int bits = optimal[index - best_length[best_length_size]]->bits + elias_bits(best_length[best_length_size] - 1);
                        do {
                            best_length_size++;
                            int bits2 = optimal[index - best_length_size]->bits + elias_bits(best_length_size - 1);
                            if (bits2 <= bits) {
                                best_length[best_length_size] = best_length_size;
                                bits = bits2;
                            } else {
                                best_length[best_length_size] = best_length[best_length_size - 1];
                            }
                        } while (best_length_size < match_length[offset]);
                    }
                    int length = best_length[match_length[offset]];
                    int bits = optimal[index - length]->bits + 8 + elias_bits((offset - 1) / 128 + 1) + elias_bits(length - 1);
                    if (!last_match[offset] || last_match[offset]->index != index || last_match[offset]->bits > bits) {
                        assign_block(&last_match[offset], allocate_block(bits, index, offset, optimal[index - length]));
                        if (!optimal[index] || optimal[index]->bits > bits)
                            assign_block(&optimal[index], last_match[offset]);
                    }
                }
            } else {
                match_length[offset] = 0;
                if (last_match[offset]) {
                    int length = index - last_match[offset]->index;
                    int bits = last_match[offset]->bits + 1 + elias_bits(length) + length * 8;
                    assign_block(&last_literal[offset], allocate_block(bits, index, 0, last_match[offset]));
                    if (!optimal[index] || optimal[index]->bits > bits)
                        assign_block(&optimal[index], last_literal[offset]);
                }
            }
        }
        if (index == 0) {
            int bits = last_match[INITIAL_OFFSET]->bits + 1 + elias_bits(1) + 8;
            assign_block(&last_literal[INITIAL_OFFSET], allocate_block(bits, 0, 0, last_match[INITIAL_OFFSET]));
            assign_block(&optimal[0], last_literal[INITIAL_OFFSET]);
        }
    }

    Block *res = optimal[input_size - 1];
    free(last_literal);
    free(last_match);
    free(optimal);
    free(match_length);
    free(best_length);
    return res;
}

typedef struct {
    uint8_t *buf;
    int cap;
    int pos;
    int bit_pos;
    int bit_mask;
} Writer;

static void write_byte(Writer *w, uint8_t b) {
    if (w->pos >= w->cap) {
        w->cap *= 2;
        w->buf = (uint8_t *)realloc(w->buf, (size_t)w->cap);
    }
    w->buf[w->pos++] = b;
}

static void write_bit(Writer *w, int bit) {
    if (w->bit_mask == 0) {
        w->bit_mask = 128;
        w->bit_pos = w->pos;
        write_byte(w, 0);
    }
    if (bit) w->buf[w->bit_pos] |= (uint8_t)w->bit_mask;
    w->bit_mask >>= 1;
}

static void write_elias(Writer *w, int value) {
    int i = 1;
    while ((i << 1) <= value) i <<= 1;
    while ((i >>= 1) > 0) {
        write_bit(w, 0);
        write_bit(w, (value & i) ? 1 : 0);
    }
    write_bit(w, 1);
}

static void write_elias_tail(Writer *w, int value) {
    if (value == 1) return;
    int i = 1;
    while ((i << 1) <= value) i <<= 1;
    i >>= 1;
    write_bit(w, (value & i) ? 1 : 0);
    while ((i >>= 1) > 0) {
        write_bit(w, 0);
        write_bit(w, (value & i) ? 1 : 0);
    }
    write_bit(w, 1);
}

static uint8_t *compress_blocks(Block *optimal, const uint8_t *input, int input_size, int *out_size) {
    Block *prev = NULL, *next = NULL, *cur = optimal;
    while (cur) {
        next = cur->chain;
        cur->chain = prev;
        prev = cur;
        cur = next;
    }

    Writer w;
    w.cap = input_size + 1024;
    w.buf = (uint8_t *)malloc((size_t)w.cap);
    w.pos = 0;
    w.bit_pos = 0;
    w.bit_mask = 0;

    int last_offset = INITIAL_OFFSET;
    int input_index = 0;
    int after_literal = 0;

    for (cur = prev->chain; cur != NULL; cur = cur->chain) {
        int length = cur->index - input_index + 1;
        if (cur->offset == 0) {
            if (input_index > 0) write_bit(&w, 0);
            write_elias(&w, length);
            for (int i = 0; i < length; i++)
                write_byte(&w, input[input_index++]);
            after_literal = 1;
        } else if (after_literal && cur->offset == last_offset) {
            write_bit(&w, 0);
            write_elias(&w, length);
            input_index += length;
            after_literal = 0;
        } else {
            write_bit(&w, 1);
            int off_m1 = cur->offset - 1;
            write_elias(&w, (off_m1 >> 7) + 1);
            int len_m1 = length - 1;
            uint8_t lsb = (uint8_t)(((off_m1 & 0x7F) << 1) | (len_m1 == 1 ? 1 : 0));
            write_byte(&w, lsb);
            write_elias_tail(&w, len_m1);
            last_offset = cur->offset;
            input_index += length;
            after_literal = 0;
        }
    }

    write_bit(&w, 1);
    write_elias(&w, 256);

    *out_size = w.pos;
    return w.buf;
}

typedef struct {
    const uint8_t *src;
    int pos;
    int len;
    uint8_t bitbuf;
} Reader;

static int r_bit(Reader *r) {
    uint16_t v = (uint16_t)r->bitbuf << 1;
    r->bitbuf = (uint8_t)v;
    if (r->bitbuf == 0) {
        if (r->pos >= r->len) { fprintf(stderr, "Truncated ZX0 stream!\n"); exit(2); }
        uint8_t b = r->src[r->pos++];
        v = ((uint16_t)b << 1) | 1;
        r->bitbuf = (uint8_t)v;
    }
    return (v >> 8) & 1;
}

static int r_elias(Reader *r) {
    int v = 1;
    while (!r_bit(r)) {
        v = (v << 1) | r_bit(r);
    }
    return v;
}

static int verify_decompress(const uint8_t *comp, int comp_size, const uint8_t *orig, int orig_size) {
    uint8_t *out = (uint8_t *)malloc((size_t)orig_size + 4096);
    Reader r = { comp, 0, comp_size, 0x80 };
    int out_pos = 0;
    int last_off = 1;

    for (;;) {
        int lit_len = r_elias(&r);
        for (int i = 0; i < lit_len; i++) {
            if (out_pos >= orig_size + 4096) { fprintf(stderr, "Overflow!\n"); free(out); return 0; }
            out[out_pos++] = r.src[r.pos++];
        }
        int bit = r_bit(&r);
        if (!bit) {
            int clen = r_elias(&r);
            for (int i = 0; i < clen; i++) {
                out[out_pos] = out[out_pos - last_off];
                out_pos++;
            }
            if (r_bit(&r)) goto new_offset;
            continue;
        }
    new_offset:;
        int msb = r_elias(&r) - 1;
        if (msb == 255) break;
        uint8_t raw = r.src[r.pos++];
        last_off = (msb << 7) | (raw >> 1);
        last_off += 1;
        int mlen = 1;
        if ((raw & 1) == 0) {
            do {
                mlen = (mlen << 1) | r_bit(&r);
            } while (!r_bit(&r));
        }
        mlen += 1;
        for (int i = 0; i < mlen; i++) {
            out[out_pos] = out[out_pos - last_off];
            out_pos++;
        }
        if (r_bit(&r)) goto new_offset;
    }

    bcj_decode(out, out_pos);

    int ok = (out_pos == orig_size) && (memcmp(out, orig, (size_t)orig_size) == 0);
    if (!ok) {
        fprintf(stderr, "VERIFY FAILED: out_pos=%d orig_size=%d\n", out_pos, orig_size);
        for (int i = 0; i < orig_size && i < out_pos; i++) {
            if (out[i] != orig[i]) {
                fprintf(stderr, "First mismatch at byte %d: got 0x%02x want 0x%02x\n", i, out[i], orig[i]);
                break;
            }
        }
    }
    free(out);
    return ok;
}

int main(int argc, char **argv) {
    if (argc != 3) {
        fprintf(stderr, "Usage: %s <input.bin> <output.zx0>\n", argv[0]);
        return 1;
    }
    FILE *fi = fopen(argv[1], "rb");
    if (!fi) { perror("fopen input"); return 1; }
    fseek(fi, 0, SEEK_END);
    int in_size = (int)ftell(fi);
    fseek(fi, 0, SEEK_SET);
    uint8_t *orig_buf = (uint8_t *)malloc((size_t)in_size);
    if ((int)fread(orig_buf, 1, (size_t)in_size, fi) != in_size) { fprintf(stderr, "read err\n"); return 1; }
    fclose(fi);

    uint8_t *filt_buf = (uint8_t *)malloc((size_t)in_size);
    memcpy(filt_buf, orig_buf, (size_t)in_size);
    bcj_encode(filt_buf, in_size);

    Block *opt = optimize(filt_buf, in_size);
    int out_size = 0;
    uint8_t *out_buf = compress_blocks(opt, filt_buf, in_size, &out_size);

    if (!verify_decompress(out_buf, out_size, orig_buf, in_size)) {
        return 2;
    }

    FILE *fo = fopen(argv[2], "wb");
    if (!fo) { perror("fopen output"); return 1; }
    fwrite(out_buf, 1, (size_t)out_size, fo);
    fclose(fo);

    free(out_buf);
    free(filt_buf);
    free(orig_buf);
    return 0;
}
