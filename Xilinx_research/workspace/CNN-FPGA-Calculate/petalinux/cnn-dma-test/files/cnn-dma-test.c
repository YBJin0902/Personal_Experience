#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdarg.h>
#include <limits.h>

#include <fcntl.h>
#include <unistd.h>

#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>

#include <errno.h>
#include <string.h>
#include <time.h>
#include <ctype.h>
#include <setjmp.h>

#include <jpeglib.h>
#include <libraw/libraw.h>


/* =========================================================
 * Device / Address
 * =========================================================
 */

#define CNN_DMA_DEVICE "/dev/cnn_dma"
#define DEV_MEM_DEVICE "/dev/mem"

#define CNN_BASE_ADDR 0xB0070000UL
#define CNN_MAP_SIZE  0x1000U

#define CNN_LOG_DIR \
    "/home/petalinux/local_dimming_cnn_log"


/* =========================================================
 * CNN Register Map
 * =========================================================
 */

#define CNN_REG_CONTROL          0x000U
#define CNN_REG_STATUS           0x004U
#define CNN_REG_IMAGE_WIDTH      0x008U
#define CNN_REG_IMAGE_HEIGHT     0x00CU
#define CNN_REG_PIXEL_COUNT      0x010U
#define CNN_REG_CNN_CYCLE_COUNT  0x014U
#define CNN_REG_FRAME_COUNT      0x018U
#define CNN_REG_ERROR_CODE       0x01CU

#define CNN_REG_DEBUG_STATUS     0x020U
#define CNN_REG_CORE_STATE       0x024U
#define CNN_REG_PRE_STATE        0x028U

#define CNN_REG_OUTPUT_BASE      0x100U


/* =========================================================
 * CNN Control / Status Bits
 * =========================================================
 */

#define CNN_CONTROL_START      (1U << 0)
#define CNN_CONTROL_SOFT_RESET (1U << 1)

#define CNN_STATUS_BUSY  (1U << 0)
#define CNN_STATUS_DONE  (1U << 1)
#define CNN_STATUS_ERROR (1U << 2)


/* =========================================================
 * Debug Status Bits
 * =========================================================
 */

#define CNN_DEBUG_READY_PIXELS (1U << 0)
#define CNN_DEBUG_AXIS_TREADY  (1U << 5)


/* =========================================================
 * CNN Output
 * =========================================================
 */

#define CNN_ZONE_COLS 24U
#define CNN_ZONE_ROWS 8U

#define CNN_OUTPUT_COUNT      (CNN_ZONE_COLS * CNN_ZONE_ROWS)
#define CNN_OUTPUT_WORD_COUNT (CNN_OUTPUT_COUNT / 4U)


/* =========================================================
 * Default Synthetic Test
 * =========================================================
 */

#define DEFAULT_IMAGE_WIDTH  47U
#define DEFAULT_IMAGE_HEIGHT 15U

#define TEST_R 0x20U
#define TEST_G 0x40U
#define TEST_B 0x60U

#define TEST_PIXEL \
    (((uint32_t)TEST_R << 16) | \
     ((uint32_t)TEST_G << 8)  | \
     ((uint32_t)TEST_B))

#define BYTES_PER_DMA_PIXEL 4U


/* =========================================================
 * Timeout
 * =========================================================
 */

#define CNN_READY_TIMEOUT_MS 1000U
#define CNN_DONE_TIMEOUT_MS  10000U
#define DMA_TIMEOUT_MS       10000U


/* =========================================================
 * 47x15 Golden Values
 * =========================================================
 */

#define GOLDEN_WIDTH       47U
#define GOLDEN_HEIGHT      15U
#define GOLDEN_PIXEL_COUNT 705U
#define GOLDEN_CNN_CYCLES  447589U


/* =========================================================
 * DMA IOCTL
 * =========================================================
 */

#define CNN_DMA_IOC_MAGIC 'C'

struct cnn_dma_info
{
    uint32_t buffer_size;
    uint32_t max_transfer_size;
    uint64_t dma_handle;
};

struct cnn_dma_transfer
{
    uint32_t length;
    uint32_t timeout_ms;
};

struct cnn_dma_status
{
    uint32_t state;
    int32_t error;
    uint32_t length;
    uint32_t reserved0;
};

#define CNN_DMA_GET_INFO \
    _IOR(CNN_DMA_IOC_MAGIC, 0x01, struct cnn_dma_info)

#define CNN_DMA_START \
    _IOW(CNN_DMA_IOC_MAGIC, 0x02, struct cnn_dma_transfer)

#define CNN_DMA_GET_STATUS \
    _IOR(CNN_DMA_IOC_MAGIC, 0x03, struct cnn_dma_status)

enum cnn_dma_state
{
    CNN_DMA_STATE_IDLE = 0,
    CNN_DMA_STATE_BUSY = 1,
    CNN_DMA_STATE_DONE = 2,
    CNN_DMA_STATE_ERROR = 3,
};


/* =========================================================
 * Image Source
 * =========================================================
 */

enum image_source_type
{
    IMAGE_SOURCE_SYNTHETIC = 0,
    IMAGE_SOURCE_PPM = 1,
    IMAGE_SOURCE_JPEG = 2,
    IMAGE_SOURCE_DNG = 3,
    IMAGE_SOURCE_VIDEO = 4,
};

struct image_source
{
    enum image_source_type type;

    uint32_t width;
    uint32_t height;

    uint8_t *rgb888;

    char description[256];
};

struct video_decoder
{
    FILE *stream;
    pid_t child_pid;
    uint32_t frame_limit;
    uint32_t frame_index;
    char path[512];
};


/* =========================================================
 * Log Helper
 * =========================================================
 */

static void log_printf(FILE *log_file, const char *fmt, ...)
{
    va_list args;
    va_list args_copy;

    va_start(args, fmt);
    va_copy(args_copy, args);

    vprintf(fmt, args);

    if (log_file)
    {
        vfprintf(log_file, fmt, args_copy);
        fflush(log_file);
    }

    va_end(args_copy);
    va_end(args);
}


/* =========================================================
 * DMA State String
 * =========================================================
 */

static const char *cnn_dma_state_string(uint32_t state)
{
    switch (state)
    {
        case CNN_DMA_STATE_IDLE:
            return "IDLE";

        case CNN_DMA_STATE_BUSY:
            return "BUSY";

        case CNN_DMA_STATE_DONE:
            return "DONE";

        case CNN_DMA_STATE_ERROR:
            return "ERROR";

        default:
            return "UNKNOWN";
    }
}


/* =========================================================
 * MMIO Helpers
 * =========================================================
 */

static inline void cnn_write_reg(volatile uint8_t *cnn_regs,
                                 uint32_t offset,
                                 uint32_t value)
{
    volatile uint32_t *reg;

    reg = (volatile uint32_t *)(cnn_regs + offset);

    *reg = value;

    __sync_synchronize();
}

static inline uint32_t cnn_read_reg(volatile uint8_t *cnn_regs,
                                    uint32_t offset)
{
    volatile uint32_t *reg;
    uint32_t value;

    reg = (volatile uint32_t *)(cnn_regs + offset);

    __sync_synchronize();
    value = *reg;
    __sync_synchronize();

    return value;
}


/* =========================================================
 * CNN Control
 * =========================================================
 */

static void cnn_soft_reset(volatile uint8_t *cnn_regs)
{
    cnn_write_reg(cnn_regs, CNN_REG_CONTROL, CNN_CONTROL_SOFT_RESET);
    cnn_write_reg(cnn_regs, CNN_REG_CONTROL, 0U);

    usleep(1000);
}

static void cnn_start(volatile uint8_t *cnn_regs)
{
    cnn_write_reg(cnn_regs, CNN_REG_CONTROL, CNN_CONTROL_START);
    cnn_write_reg(cnn_regs, CNN_REG_CONTROL, 0U);
}

static int cnn_wait_ready(volatile uint8_t *cnn_regs, uint32_t timeout_ms)
{
    uint32_t elapsed_ms;
    uint32_t debug_status;

    for (elapsed_ms = 0U; elapsed_ms <= timeout_ms; elapsed_ms++)
    {
        debug_status = cnn_read_reg(cnn_regs, CNN_REG_DEBUG_STATUS);

        if ((debug_status & CNN_DEBUG_READY_PIXELS) &&
            (debug_status & CNN_DEBUG_AXIS_TREADY))
        {
            return 0;
        }

        usleep(1000);
    }

    return -ETIMEDOUT;
}

static int cnn_wait_done(volatile uint8_t *cnn_regs, uint32_t timeout_ms)
{
    uint32_t elapsed_ms;
    uint32_t status;

    for (elapsed_ms = 0U; elapsed_ms <= timeout_ms; elapsed_ms++)
    {
        status = cnn_read_reg(cnn_regs, CNN_REG_STATUS);

        if (status & CNN_STATUS_ERROR)
        {
            return -EIO;
        }

        if (status & CNN_STATUS_DONE)
        {
            return 0;
        }

        usleep(1000);
    }

    return -ETIMEDOUT;
}


/* =========================================================
 * PPM Helpers
 * =========================================================
 */

static int ppm_read_token(FILE *fp, char *buffer, size_t buffer_size)
{
    int c;
    size_t index;

    if (!fp || !buffer || buffer_size == 0U)
    {
        return -EINVAL;
    }

    for (;;)
    {
        c = fgetc(fp);

        if (c == EOF)
        {
            return -EINVAL;
        }

        if (isspace((unsigned char)c))
        {
            continue;
        }

        if (c == '#')
        {
            while (c != '\n' && c != EOF)
            {
                c = fgetc(fp);
            }

            continue;
        }

        break;
    }

    index = 0U;

    while (c != EOF &&
           !isspace((unsigned char)c) &&
           c != '#')
    {
        if ((index + 1U) >= buffer_size)
        {
            return -ENOSPC;
        }

        buffer[index++] = (char)c;
        c = fgetc(fp);
    }

    if (c == '#')
    {
        while (c != '\n' && c != EOF)
        {
            c = fgetc(fp);
        }
    }

    buffer[index] = '\0';

    return 0;
}

static int load_ppm_p6(const char *path, struct image_source *image)
{
    FILE *fp;
    char token[64];

    unsigned long width;
    unsigned long height;
    unsigned long max_value;

    uint64_t pixel_count_64;
    uint64_t rgb_size_64;

    size_t rgb_size;
    uint32_t i;

    int ret;

    fp = fopen(path, "rb");

    if (!fp)
    {
        fprintf(stderr, "ERROR: cannot open PPM: %s\n", path);
        return -errno;
    }

    ret = ppm_read_token(fp, token, sizeof(token));

    if (ret)
    {
        fprintf(stderr, "ERROR: failed to read PPM magic\n");
        fclose(fp);
        return ret;
    }

    if (strcmp(token, "P6") != 0)
    {
        fprintf(stderr,
                "ERROR: unsupported PPM format: %s\n"
                "       Current application requires binary PPM P6.\n",
                token);

        fclose(fp);
        return -EINVAL;
    }

    ret = ppm_read_token(fp, token, sizeof(token));

    if (ret)
    {
        fprintf(stderr, "ERROR: failed to read PPM width\n");
        fclose(fp);
        return ret;
    }

    width = strtoul(token, NULL, 10);

    ret = ppm_read_token(fp, token, sizeof(token));

    if (ret)
    {
        fprintf(stderr, "ERROR: failed to read PPM height\n");
        fclose(fp);
        return ret;
    }

    height = strtoul(token, NULL, 10);

    ret = ppm_read_token(fp, token, sizeof(token));

    if (ret)
    {
        fprintf(stderr, "ERROR: failed to read PPM max value\n");
        fclose(fp);
        return ret;
    }

    max_value = strtoul(token, NULL, 10);

    printf("[PPM] Width     = %lu\n", width);
    printf("[PPM] Height    = %lu\n", height);
    printf("[PPM] Max value = %lu\n", max_value);

    if (width == 0UL || height == 0UL)
    {
        fprintf(stderr,
                "ERROR: invalid PPM resolution: %lux%lu\n",
                width,
                height);

        fclose(fp);
        return -EINVAL;
    }

    /* CNN width/height registers are currently 16-bit. */
    if (width > UINT16_MAX || height > UINT16_MAX)
    {
        fprintf(stderr,
                "ERROR: PPM resolution %lux%lu exceeds current 16-bit CNN "
                "width/height register range\n",
                width,
                height);

        fclose(fp);
        return -EOVERFLOW;
    }

    if (max_value == 0UL || max_value > 65535UL)
    {
        fprintf(stderr,
                "ERROR: unsupported PPM max value: %lu\n",
                max_value);

        fclose(fp);
        return -EINVAL;
    }

    pixel_count_64 = (uint64_t)width * (uint64_t)height;
    rgb_size_64 = pixel_count_64 * 3ULL;

    if (rgb_size_64 > SIZE_MAX)
    {
        fclose(fp);
        return -EOVERFLOW;
    }

    rgb_size = (size_t)rgb_size_64;

    image->rgb888 = malloc(rgb_size);

    if (!image->rgb888)
    {
        fclose(fp);
        return -ENOMEM;
    }

    /*
     * PPM P6:
     * max_value <= 255   -> 1 byte/sample
     * max_value >= 256   -> 2 bytes/sample, big-endian
     *
     * Internally this application always converts to RGB888.
     */
    if (max_value <= 255UL)
    {
        for (i = 0U; i < (uint32_t)pixel_count_64; i++)
        {
            int r_raw;
            int g_raw;
            int b_raw;

            r_raw = fgetc(fp);
            g_raw = fgetc(fp);
            b_raw = fgetc(fp);

            if (r_raw == EOF || g_raw == EOF || b_raw == EOF)
            {
                fprintf(stderr,
                        "ERROR: unexpected end of PPM pixel data at pixel %u\n",
                        i);

                free(image->rgb888);
                image->rgb888 = NULL;
                fclose(fp);
                return -EIO;
            }

            image->rgb888[(i * 3U) + 0U] =
                (uint8_t)(((uint32_t)r_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);

            image->rgb888[(i * 3U) + 1U] =
                (uint8_t)(((uint32_t)g_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);

            image->rgb888[(i * 3U) + 2U] =
                (uint8_t)(((uint32_t)b_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);
        }
    }
    else
    {
        for (i = 0U; i < (uint32_t)pixel_count_64; i++)
        {
            int r_hi;
            int r_lo;
            int g_hi;
            int g_lo;
            int b_hi;
            int b_lo;

            uint32_t r_raw;
            uint32_t g_raw;
            uint32_t b_raw;

            r_hi = fgetc(fp);
            r_lo = fgetc(fp);
            g_hi = fgetc(fp);
            g_lo = fgetc(fp);
            b_hi = fgetc(fp);
            b_lo = fgetc(fp);

            if (r_hi == EOF || r_lo == EOF ||
                g_hi == EOF || g_lo == EOF ||
                b_hi == EOF || b_lo == EOF)
            {
                fprintf(stderr,
                        "ERROR: unexpected end of 16-bit PPM pixel data "
                        "at pixel %u\n",
                        i);

                free(image->rgb888);
                image->rgb888 = NULL;
                fclose(fp);
                return -EIO;
            }

            r_raw = ((uint32_t)(uint8_t)r_hi << 8) |
                    (uint32_t)(uint8_t)r_lo;

            g_raw = ((uint32_t)(uint8_t)g_hi << 8) |
                    (uint32_t)(uint8_t)g_lo;

            b_raw = ((uint32_t)(uint8_t)b_hi << 8) |
                    (uint32_t)(uint8_t)b_lo;

            image->rgb888[(i * 3U) + 0U] =
                (uint8_t)((r_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);

            image->rgb888[(i * 3U) + 1U] =
                (uint8_t)((g_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);

            image->rgb888[(i * 3U) + 2U] =
                (uint8_t)((b_raw * 255U + (uint32_t)(max_value / 2UL)) /
                          (uint32_t)max_value);
        }
    }

    fclose(fp);

    image->type = IMAGE_SOURCE_PPM;
    image->width = (uint32_t)width;
    image->height = (uint32_t)height;

    snprintf(image->description,
             sizeof(image->description),
             "PPM P6: %s",
             path);

    printf("[PPM] RGB888 conversion complete: %zu bytes\n", rgb_size);

    return 0;
}


/* =========================================================
 * Video Decoder
 *
 * ffmpeg emits one binary PPM image per decoded video frame.
 * fork/exec is used directly so the input path is never parsed by a shell.
 * =========================================================
 */

static int video_decoder_open(struct video_decoder *decoder,
                              const char *path,
                              uint32_t frame_limit)
{
    int pipe_fd[2];
    pid_t pid;
    char frame_limit_text[32];

    if (!decoder || !path || frame_limit == 0U)
    {
        return -EINVAL;
    }

    memset(decoder, 0, sizeof(*decoder));
    decoder->child_pid = -1;

    if (strlen(path) >= sizeof(decoder->path))
    {
        return -ENAMETOOLONG;
    }

    if (pipe(pipe_fd) != 0)
    {
        return -errno;
    }

    snprintf(frame_limit_text,
             sizeof(frame_limit_text),
             "%u",
             frame_limit);

    pid = fork();

    if (pid < 0)
    {
        int saved_errno = errno;
        close(pipe_fd[0]);
        close(pipe_fd[1]);
        return -saved_errno;
    }

    if (pid == 0)
    {
        close(pipe_fd[0]);

        if (dup2(pipe_fd[1], STDOUT_FILENO) < 0)
        {
            _exit(126);
        }

        close(pipe_fd[1]);

        execlp("ffmpeg",
               "ffmpeg",
               "-nostdin",
               "-hide_banner",
               "-loglevel",
               "error",
               "-i",
               path,
               "-an",
               "-sn",
               "-dn",
               "-frames:v",
               frame_limit_text,
               "-pix_fmt",
               "rgb24",
               "-f",
               "image2pipe",
               "-vcodec",
               "ppm",
               "pipe:1",
               (char *)NULL);

        _exit(127);
    }

    close(pipe_fd[1]);

    decoder->stream = fdopen(pipe_fd[0], "rb");

    if (!decoder->stream)
    {
        int saved_errno = errno;
        close(pipe_fd[0]);
        (void)waitpid(pid, NULL, 0);
        return -saved_errno;
    }

    decoder->child_pid = pid;
    decoder->frame_limit = frame_limit;
    decoder->frame_index = 0U;
    snprintf(decoder->path, sizeof(decoder->path), "%s", path);

    return 0;
}

static int video_decoder_read_frame(struct video_decoder *decoder,
                                    struct image_source *image)
{
    char token[64];
    unsigned long width;
    unsigned long height;
    unsigned long max_value;
    uint64_t rgb_size_64;
    size_t rgb_size;
    int c;
    int ret;

    if (!decoder || !decoder->stream || !image)
    {
        return -EINVAL;
    }

    if (decoder->frame_index >= decoder->frame_limit)
    {
        return 1;
    }

    memset(image, 0, sizeof(*image));

    c = fgetc(decoder->stream);

    if (c == EOF)
    {
        return 1;
    }

    if (ungetc(c, decoder->stream) == EOF)
    {
        return -EIO;
    }

    ret = ppm_read_token(decoder->stream, token, sizeof(token));

    if (ret || strcmp(token, "P6") != 0)
    {
        return ret ? ret : -EINVAL;
    }

    ret = ppm_read_token(decoder->stream, token, sizeof(token));
    if (ret)
        return ret;
    width = strtoul(token, NULL, 10);

    ret = ppm_read_token(decoder->stream, token, sizeof(token));
    if (ret)
        return ret;
    height = strtoul(token, NULL, 10);

    ret = ppm_read_token(decoder->stream, token, sizeof(token));
    if (ret)
        return ret;
    max_value = strtoul(token, NULL, 10);

    if (width == 0UL || height == 0UL ||
        width > UINT16_MAX || height > UINT16_MAX ||
        max_value != 255UL)
    {
        return -EINVAL;
    }

    rgb_size_64 = (uint64_t)width * (uint64_t)height * 3ULL;

    if (rgb_size_64 > SIZE_MAX)
    {
        return -EOVERFLOW;
    }

    rgb_size = (size_t)rgb_size_64;
    image->rgb888 = malloc(rgb_size);

    if (!image->rgb888)
    {
        return -ENOMEM;
    }

    if (fread(image->rgb888, 1U, rgb_size, decoder->stream) != rgb_size)
    {
        free(image->rgb888);
        image->rgb888 = NULL;
        return -EIO;
    }

    image->type = IMAGE_SOURCE_VIDEO;
    image->width = (uint32_t)width;
    image->height = (uint32_t)height;

    snprintf(image->description,
             sizeof(image->description),
             "Video frame %u: %.200s",
             decoder->frame_index,
             decoder->path);

    decoder->frame_index++;

    return 0;
}

static int video_decoder_close(struct video_decoder *decoder)
{
    int status;

    if (!decoder)
    {
        return -EINVAL;
    }

    if (decoder->stream)
    {
        fclose(decoder->stream);
        decoder->stream = NULL;
    }

    if (decoder->child_pid <= 0)
    {
        return 0;
    }

    if (waitpid(decoder->child_pid, &status, 0) < 0)
    {
        decoder->child_pid = -1;
        return -errno;
    }

    decoder->child_pid = -1;

    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
    {
        return -EIO;
    }

    return 0;
}


/* =========================================================
 * JPEG Helpers
 * =========================================================
 */

struct jpeg_error_context
{
    struct jpeg_error_mgr manager;
    jmp_buf jump_buffer;
    char message[JMSG_LENGTH_MAX];
};

static void jpeg_error_exit(j_common_ptr cinfo)
{
    struct jpeg_error_context *error_context;

    error_context = (struct jpeg_error_context *)cinfo->err;
    (*cinfo->err->format_message)(cinfo, error_context->message);
    longjmp(error_context->jump_buffer, 1);
}

static int load_jpeg(const char *path, struct image_source *image)
{
    FILE *fp;
    struct jpeg_decompress_struct cinfo;
    struct jpeg_error_context error_context;
    uint8_t *rgb888;
    uint64_t pixel_count_64;
    uint64_t rgb_size_64;
    size_t row_stride;
    int ret;

    fp = NULL;
    rgb888 = NULL;
    ret = -EIO;

    memset(&cinfo, 0, sizeof(cinfo));
    memset(&error_context, 0, sizeof(error_context));

    fp = fopen(path, "rb");

    if (!fp)
    {
        fprintf(stderr, "ERROR: cannot open JPEG: %s\n", path);
        return -errno;
    }

    cinfo.err = jpeg_std_error(&error_context.manager);
    error_context.manager.error_exit = jpeg_error_exit;

    if (setjmp(error_context.jump_buffer))
    {
        fprintf(stderr,
                "ERROR: JPEG decode failed for %s: %s\n",
                path,
                error_context.message);

        jpeg_destroy_decompress(&cinfo);
        free(rgb888);
        fclose(fp);
        return ret;
    }

    jpeg_create_decompress(&cinfo);
    jpeg_stdio_src(&cinfo, fp);

    if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK)
    {
        fprintf(stderr, "ERROR: invalid JPEG header: %s\n", path);
        ret = -EINVAL;
        goto jpeg_cleanup;
    }

    /* Ask libjpeg to convert grayscale/YCbCr/CMYK input to RGB888. */
    cinfo.out_color_space = JCS_RGB;

    if (!jpeg_start_decompress(&cinfo))
    {
        fprintf(stderr, "ERROR: cannot start JPEG decompression: %s\n", path);
        goto jpeg_cleanup;
    }

    if (cinfo.output_width == 0U || cinfo.output_height == 0U ||
        cinfo.output_components != 3)
    {
        fprintf(stderr,
                "ERROR: unsupported JPEG output format: %ux%u, %d channels\n",
                cinfo.output_width,
                cinfo.output_height,
                cinfo.output_components);

        ret = -EINVAL;
        goto jpeg_cleanup;
    }

    /* CNN width/height registers are currently 16-bit. */
    if (cinfo.output_width > UINT16_MAX ||
        cinfo.output_height > UINT16_MAX)
    {
        fprintf(stderr,
                "ERROR: JPEG resolution %ux%u exceeds current 16-bit CNN "
                "width/height register range\n",
                cinfo.output_width,
                cinfo.output_height);

        ret = -EOVERFLOW;
        goto jpeg_cleanup;
    }

    pixel_count_64 =
        (uint64_t)cinfo.output_width * (uint64_t)cinfo.output_height;
    rgb_size_64 = pixel_count_64 * 3ULL;

    if (rgb_size_64 > SIZE_MAX)
    {
        ret = -EOVERFLOW;
        goto jpeg_cleanup;
    }

    rgb888 = malloc((size_t)rgb_size_64);

    if (!rgb888)
    {
        ret = -ENOMEM;
        goto jpeg_cleanup;
    }

    row_stride = (size_t)cinfo.output_width * 3U;

    while (cinfo.output_scanline < cinfo.output_height)
    {
        JSAMPROW row_pointer[1];
        JDIMENSION lines_read;

        row_pointer[0] =
            rgb888 + ((size_t)cinfo.output_scanline * row_stride);

        lines_read = jpeg_read_scanlines(&cinfo, row_pointer, 1U);

        if (lines_read != 1U)
        {
            fprintf(stderr,
                    "ERROR: failed to decode JPEG scanline %u\n",
                    cinfo.output_scanline);

            goto jpeg_cleanup;
        }
    }

    if (!jpeg_finish_decompress(&cinfo))
    {
        fprintf(stderr, "ERROR: cannot finish JPEG decompression: %s\n", path);
        goto jpeg_cleanup;
    }

    image->type = IMAGE_SOURCE_JPEG;
    image->width = (uint32_t)cinfo.output_width;
    image->height = (uint32_t)cinfo.output_height;
    image->rgb888 = rgb888;
    rgb888 = NULL;

    snprintf(image->description,
             sizeof(image->description),
             "JPEG: %s",
             path);

    printf("[JPEG] Width  = %u\n", image->width);
    printf("[JPEG] Height = %u\n", image->height);
    printf("[JPEG] RGB888 conversion complete: %llu bytes\n",
           (unsigned long long)rgb_size_64);

    ret = 0;

jpeg_cleanup:
    jpeg_destroy_decompress(&cinfo);
    free(rgb888);
    fclose(fp);

    return ret;
}


/* =========================================================
 * DNG / Camera RAW Helpers
 * =========================================================
 */

static int load_dng(const char *path, struct image_source *image)
{
    libraw_data_t *raw;
    libraw_processed_image_t *processed;
    uint8_t *rgb888;
    uint64_t rgb_size_64;
    int raw_error;
    int ret;

    raw = NULL;
    processed = NULL;
    rgb888 = NULL;
    ret = -EIO;

    raw = libraw_init(0U);

    if (!raw)
    {
        fprintf(stderr, "ERROR: libraw_init failed\n");
        return -ENOMEM;
    }

    /*
     * Produce a deterministic, display-ready RGB888 image:
     *   output_color    = 1 -> sRGB
     *   output_bps      = 8 -> one byte per RGB channel
     *   use_camera_wb   = 1 -> use the DNG camera white balance
     *   no_auto_bright  = 1 -> avoid image-dependent auto exposure
     *
     * no_auto_bright is important for repeatable CNN comparisons.
     */
    raw->params.output_color = 1;
    raw->params.output_bps = 8;
    raw->params.use_camera_wb = 1;
    raw->params.no_auto_bright = 1;

    raw_error = libraw_open_file(raw, path);

    if (raw_error != LIBRAW_SUCCESS)
    {
        fprintf(stderr,
                "ERROR: cannot open DNG %s: %s\n",
                path,
                libraw_strerror(raw_error));

        ret = -EINVAL;
        goto dng_cleanup;
    }

    raw_error = libraw_unpack(raw);

    if (raw_error != LIBRAW_SUCCESS)
    {
        fprintf(stderr,
                "ERROR: cannot unpack DNG %s: %s\n",
                path,
                libraw_strerror(raw_error));

        ret = -EINVAL;
        goto dng_cleanup;
    }

    raw_error = libraw_dcraw_process(raw);

    if (raw_error != LIBRAW_SUCCESS)
    {
        fprintf(stderr,
                "ERROR: cannot process DNG %s: %s\n",
                path,
                libraw_strerror(raw_error));

        goto dng_cleanup;
    }

    processed = libraw_dcraw_make_mem_image(raw, &raw_error);

    if (!processed || raw_error != LIBRAW_SUCCESS)
    {
        fprintf(stderr,
                "ERROR: cannot create DNG RGB image %s: %s\n",
                path,
                libraw_strerror(raw_error));

        goto dng_cleanup;
    }

    if (processed->type != LIBRAW_IMAGE_BITMAP ||
        processed->colors != 3U ||
        processed->bits != 8U ||
        processed->width == 0U ||
        processed->height == 0U)
    {
        fprintf(stderr,
                "ERROR: unsupported LibRaw output: type=%u, %ux%u, "
                "colors=%u, bits=%u\n",
                processed->type,
                processed->width,
                processed->height,
                processed->colors,
                processed->bits);

        ret = -EINVAL;
        goto dng_cleanup;
    }

    rgb_size_64 =
        (uint64_t)processed->width *
        (uint64_t)processed->height * 3ULL;

    if (rgb_size_64 > SIZE_MAX ||
        processed->data_size < rgb_size_64)
    {
        fprintf(stderr, "ERROR: invalid DNG RGB buffer size\n");
        ret = -EOVERFLOW;
        goto dng_cleanup;
    }

    rgb888 = malloc((size_t)rgb_size_64);

    if (!rgb888)
    {
        ret = -ENOMEM;
        goto dng_cleanup;
    }

    memcpy(rgb888, processed->data, (size_t)rgb_size_64);

    image->type = IMAGE_SOURCE_DNG;
    image->width = processed->width;
    image->height = processed->height;
    image->rgb888 = rgb888;
    rgb888 = NULL;

    snprintf(image->description,
             sizeof(image->description),
             "DNG via LibRaw: %s",
             path);

    printf("[DNG] Width  = %u\n", image->width);
    printf("[DNG] Height = %u\n", image->height);
    printf("[DNG] RGB888 conversion complete: %llu bytes\n",
           (unsigned long long)rgb_size_64);

    ret = 0;

dng_cleanup:
    free(rgb888);

    if (processed)
    {
        libraw_dcraw_clear_mem(processed);
    }

    libraw_close(raw);

    return ret;
}


/* =========================================================
 * Image Source
 * =========================================================
 */

static void prepare_default_image(struct image_source *image)
{
    memset(image, 0, sizeof(*image));

    image->type = IMAGE_SOURCE_SYNTHETIC;
    image->width = DEFAULT_IMAGE_WIDTH;
    image->height = DEFAULT_IMAGE_HEIGHT;

    snprintf(image->description,
             sizeof(image->description),
             "Synthetic RGB(%u,%u,%u)",
             TEST_R,
             TEST_G,
             TEST_B);
}

static void release_image(struct image_source *image)
{
    if (image->rgb888)
    {
        free(image->rgb888);
        image->rgb888 = NULL;
    }
}


/* =========================================================
 * Pack Image Into DMA Buffer
 * =========================================================
 */

static int pack_image_to_dma(const struct image_source *image,
                             uint32_t *dma_pixels,
                             uint32_t dma_pixel_capacity)
{
    uint64_t pixel_count_64;
    uint32_t pixel_count;
    uint32_t i;

    uint8_t r;
    uint8_t g;
    uint8_t b;

    pixel_count_64 =
        (uint64_t)image->width *
        (uint64_t)image->height;

    if (pixel_count_64 == 0ULL || pixel_count_64 > UINT32_MAX)
    {
        return -EOVERFLOW;
    }

    pixel_count = (uint32_t)pixel_count_64;

    if (pixel_count > dma_pixel_capacity)
    {
        return -ENOSPC;
    }

    if (image->type == IMAGE_SOURCE_SYNTHETIC)
    {
        for (i = 0U; i < pixel_count; i++)
        {
            dma_pixels[i] = TEST_PIXEL;
        }

        return 0;
    }

    if ((image->type == IMAGE_SOURCE_PPM ||
         image->type == IMAGE_SOURCE_JPEG ||
         image->type == IMAGE_SOURCE_DNG ||
         image->type == IMAGE_SOURCE_VIDEO) &&
        image->rgb888)
    {
        for (i = 0U; i < pixel_count; i++)
        {
            r = image->rgb888[(i * 3U) + 0U];
            g = image->rgb888[(i * 3U) + 1U];
            b = image->rgb888[(i * 3U) + 2U];

            dma_pixels[i] =
                ((uint32_t)r << 16) |
                ((uint32_t)g << 8) |
                (uint32_t)b;
        }

        return 0;
    }

    return -EINVAL;
}


/* =========================================================
 * Log File
 * =========================================================
 */

static FILE *create_log_file(char *log_path, size_t log_path_size)
{
    time_t now;
    struct tm local_tm;
    char timestamp[64];
    FILE *fp;

    if (mkdir(CNN_LOG_DIR, 0755) != 0 && errno != EEXIST)
    {
        fprintf(stderr,
                "ERROR: mkdir(%s) failed: %s\n",
                CNN_LOG_DIR,
                strerror(errno));

        return NULL;
    }

    now = time(NULL);

    if (!localtime_r(&now, &local_tm))
    {
        return NULL;
    }

    if (strftime(timestamp,
                 sizeof(timestamp),
                 "%Y%m%d_%H%M%S",
                 &local_tm) == 0U)
    {
        return NULL;
    }

    snprintf(log_path,
             log_path_size,
             "%s/cnn_%s.log",
             CNN_LOG_DIR,
             timestamp);

    fp = fopen(log_path, "w");

    return fp;
}


/* =========================================================
 * CNN Output Readback
 * =========================================================
 */

static void cnn_read_outputs(volatile uint8_t *cnn_regs,
                             uint8_t outputs[CNN_OUTPUT_COUNT],
                             uint32_t raw_words[CNN_OUTPUT_WORD_COUNT])
{
    uint32_t word_index;
    uint32_t word_value;

    for (word_index = 0U; word_index < CNN_OUTPUT_WORD_COUNT; word_index++)
    {
        word_value =
            cnn_read_reg(cnn_regs,
                         CNN_REG_OUTPUT_BASE + (word_index * 4U));

        raw_words[word_index] = word_value;

        outputs[(word_index * 4U) + 0U] =
            (uint8_t)(word_value & 0xFFU);

        outputs[(word_index * 4U) + 1U] =
            (uint8_t)((word_value >> 8) & 0xFFU);

        outputs[(word_index * 4U) + 2U] =
            (uint8_t)((word_value >> 16) & 0xFFU);

        outputs[(word_index * 4U) + 3U] =
            (uint8_t)((word_value >> 24) & 0xFFU);
    }
}

static void print_and_log_outputs(FILE *log_file,
                                  const uint8_t outputs[CNN_OUTPUT_COUNT],
                                  const uint32_t raw_words[CNN_OUTPUT_WORD_COUNT])
{
    uint32_t i;
    uint32_t x;
    uint32_t y;

    log_printf(log_file,
               "\n========== CNN RAW OUTPUT WORDS ==========\n");

    for (i = 0U; i < CNN_OUTPUT_WORD_COUNT; i++)
    {
        log_printf(log_file,
                   "WORD[%02u] ADDR=0x%03X VALUE=0x%08X\n",
                   i,
                   CNN_REG_OUTPUT_BASE + (i * 4U),
                   raw_words[i]);
    }

    log_printf(log_file,
               "\n========== CNN 192 OUTPUT VALUES ==========\n");

    for (i = 0U; i < CNN_OUTPUT_COUNT; i++)
    {
        log_printf(log_file,
                   "ZONE[%03u] = %3u\n",
                   i,
                   outputs[i]);
    }

    log_printf(log_file,
               "\n========== CNN 8 x 24 OUTPUT MAP ==========\n");

    for (y = 0U; y < CNN_ZONE_ROWS; y++)
    {
        log_printf(log_file, "ROW[%u] : ", y);

        for (x = 0U; x < CNN_ZONE_COLS; x++)
        {
            log_printf(log_file,
                       "%3u",
                       outputs[(y * CNN_ZONE_COLS) + x]);

            if ((x + 1U) < CNN_ZONE_COLS)
            {
                log_printf(log_file, ",");
            }
        }

        log_printf(log_file, "\n");
    }

    log_printf(log_file,
               "\n========== CNN CSV ==========\n");

    for (i = 0U; i < CNN_OUTPUT_COUNT; i++)
    {
        log_printf(log_file, "%u", outputs[i]);

        if ((i + 1U) < CNN_OUTPUT_COUNT)
        {
            log_printf(log_file, ",");
        }
    }

    log_printf(log_file, "\n");
}


/* =========================================================
 * One Frame Transaction
 * =========================================================
 */

static uint64_t monotonic_time_us(void)
{
    struct timespec ts;

    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
    {
        return 0ULL;
    }

    return ((uint64_t)ts.tv_sec * 1000000ULL) +
           ((uint64_t)ts.tv_nsec / 1000ULL);
}

static int process_one_frame(int dma_fd,
                             const struct cnn_dma_info *dma_info,
                             uint32_t *dma_pixels,
                             volatile uint8_t *cnn_regs,
                             const struct image_source *image,
                             uint32_t sequence_index,
                             uint32_t expected_frame_count,
                             FILE *log_file)
{
    struct cnn_dma_transfer transfer;
    struct cnn_dma_status dma_status;
    uint8_t cnn_outputs[CNN_OUTPUT_COUNT];
    uint32_t cnn_raw_words[CNN_OUTPUT_WORD_COUNT];
    uint64_t pixel_count_64;
    uint64_t transfer_size_64;
    uint64_t start_us;
    uint64_t dma_done_us;
    uint64_t cnn_done_us;
    uint32_t pixel_count;
    uint32_t transfer_size;
    uint32_t cnn_status;
    uint32_t pixel_counter;
    uint32_t cnn_cycle_count;
    uint32_t frame_count;
    uint32_t error_code;
    uint32_t debug_status;
    uint32_t core_state;
    uint32_t pre_state;
    int ret;

    pixel_count_64 = (uint64_t)image->width * (uint64_t)image->height;
    transfer_size_64 = pixel_count_64 * BYTES_PER_DMA_PIXEL;

    if (image->width == 0U || image->height == 0U ||
        pixel_count_64 > UINT32_MAX || transfer_size_64 > UINT32_MAX)
    {
        return -EOVERFLOW;
    }

    pixel_count = (uint32_t)pixel_count_64;
    transfer_size = (uint32_t)transfer_size_64;

    if (transfer_size > dma_info->buffer_size ||
        transfer_size > dma_info->max_transfer_size)
    {
        log_printf(log_file,
                   "ERROR: frame %u requires %u DMA bytes; buffer=%u max=%u\n",
                   sequence_index,
                   transfer_size,
                   dma_info->buffer_size,
                   dma_info->max_transfer_size);
        return -ENOSPC;
    }

    log_printf(log_file,
               "\n============================================================\n"
               " FRAME %u\n"
               "============================================================\n"
               "Source            : %s\n"
               "Image size        : %u x %u\n"
               "Pixel count       : %u\n"
               "DMA transfer size : %u bytes\n",
               sequence_index,
               image->description,
               image->width,
               image->height,
               pixel_count,
               transfer_size);

    ret = pack_image_to_dma(image,
                            dma_pixels,
                            dma_info->buffer_size / BYTES_PER_DMA_PIXEL);

    if (ret)
    {
        log_printf(log_file,
                   "ERROR: frame %u packing failed: %s (%d)\n",
                   sequence_index,
                   strerror(-ret),
                   ret);
        return ret;
    }

    log_printf(log_file,
               "First pixel = 0x%08X, last pixel = 0x%08X\n",
               dma_pixels[0],
               dma_pixels[pixel_count - 1U]);

    cnn_write_reg(cnn_regs, CNN_REG_IMAGE_WIDTH, image->width);
    cnn_write_reg(cnn_regs, CNN_REG_IMAGE_HEIGHT, image->height);

    start_us = monotonic_time_us();
    cnn_start(cnn_regs);

    ret = cnn_wait_ready(cnn_regs, CNN_READY_TIMEOUT_MS);

    if (ret)
    {
        log_printf(log_file,
                   "ERROR: frame %u CNN did not assert TREADY\n",
                   sequence_index);
        return ret;
    }

    memset(&transfer, 0, sizeof(transfer));
    transfer.length = transfer_size;
    transfer.timeout_ms = DMA_TIMEOUT_MS;

    ret = ioctl(dma_fd, CNN_DMA_START, &transfer);
    dma_done_us = monotonic_time_us();

    if (ret < 0)
    {
        ret = -errno;
        log_printf(log_file,
                   "ERROR: frame %u DMA START failed: %s\n",
                   sequence_index,
                   strerror(-ret));
        return ret;
    }

    memset(&dma_status, 0, sizeof(dma_status));

    if (ioctl(dma_fd, CNN_DMA_GET_STATUS, &dma_status) < 0)
    {
        return -errno;
    }

    if (dma_status.state != CNN_DMA_STATE_DONE ||
        dma_status.error != 0 ||
        dma_status.length != transfer_size)
    {
        log_printf(log_file,
                   "ERROR: frame %u DMA validation failed: state=%s error=%d "
                   "length=%u\n",
                   sequence_index,
                   cnn_dma_state_string(dma_status.state),
                   dma_status.error,
                   dma_status.length);
        return -EIO;
    }

    ret = cnn_wait_done(cnn_regs, CNN_DONE_TIMEOUT_MS);
    cnn_done_us = monotonic_time_us();

    cnn_status = cnn_read_reg(cnn_regs, CNN_REG_STATUS);
    pixel_counter = cnn_read_reg(cnn_regs, CNN_REG_PIXEL_COUNT);
    cnn_cycle_count = cnn_read_reg(cnn_regs, CNN_REG_CNN_CYCLE_COUNT);
    frame_count = cnn_read_reg(cnn_regs, CNN_REG_FRAME_COUNT);
    error_code = cnn_read_reg(cnn_regs, CNN_REG_ERROR_CODE);
    debug_status = cnn_read_reg(cnn_regs, CNN_REG_DEBUG_STATUS);
    core_state = cnn_read_reg(cnn_regs, CNN_REG_CORE_STATE);
    pre_state = cnn_read_reg(cnn_regs, CNN_REG_PRE_STATE);

    log_printf(log_file,
               "STATUS          = 0x%08X\n"
               "PIXEL_COUNT     = %u\n"
               "CNN_CYCLE_COUNT = %u\n"
               "FRAME_COUNT     = %u (expected %u)\n"
               "ERROR_CODE      = 0x%08X\n"
               "DEBUG_STATUS    = 0x%08X\n"
               "CORE_STATE      = 0x%08X\n"
               "PRE_STATE       = 0x%08X\n"
               "DMA elapsed     = %llu us\n"
               "CNN total       = %llu us\n",
               cnn_status,
               pixel_counter,
               cnn_cycle_count,
               frame_count,
               expected_frame_count,
               error_code,
               debug_status,
               core_state,
               pre_state,
               (unsigned long long)(dma_done_us - start_us),
               (unsigned long long)(cnn_done_us - start_us));

    if (ret ||
        !(cnn_status & CNN_STATUS_DONE) ||
        (cnn_status & CNN_STATUS_ERROR) ||
        pixel_counter != pixel_count ||
        frame_count != expected_frame_count ||
        error_code != 0U)
    {
        log_printf(log_file,
                   "ERROR: frame %u CNN result validation failed\n",
                   sequence_index);
        return ret ? ret : -EIO;
    }

    if (image->width == GOLDEN_WIDTH &&
        image->height == GOLDEN_HEIGHT &&
        cnn_cycle_count != GOLDEN_CNN_CYCLES)
    {
        log_printf(log_file,
                   "WARNING: golden CNN_CYCLE_COUNT expected=%u actual=%u\n",
                   GOLDEN_CNN_CYCLES,
                   cnn_cycle_count);
    }

    cnn_read_outputs(cnn_regs, cnn_outputs, cnn_raw_words);
    print_and_log_outputs(log_file, cnn_outputs, cnn_raw_words);

    log_printf(log_file, "FRAME %u PASS\n", sequence_index);

    return 0;
}


/* =========================================================
 * Usage
 * =========================================================
 */

static void print_usage(const char *program_name)
{
    printf(
        "Usage:\n"
        "  %s\n"
        "      Run default 47x15 synthetic RGB test.\n"
        "\n"
        "  %s --ppm image.ppm\n"
        "      Load a binary PPM P6 image using its original width/height.\n"
        "      Both 8-bit and 16-bit P6 samples are accepted and converted\n"
        "      internally to RGB888.\n"
        "\n"
        "  %s --jpg image.jpg\n"
        "      Decode a JPEG image with libjpeg and send it using its\n"
        "      original width/height as RGB888 pixels.\n"
        "\n"
        "  %s --dng image.dng\n"
        "      Demosaic a DNG with LibRaw, convert it to 8-bit sRGB, and\n"
        "      send the processed image as RGB888 pixels.\n"
        "\n"
        "  %s --video video.webm --frames N\n"
        "      Decode N frames through ffmpeg and process them sequentially.\n"
        "      The CNN is soft-reset only once; FRAME_COUNT must reach N.\n"
        "\n"
        "Examples:\n"
        "  %s\n"
        "  %s --ppm /home/petalinux/fivek_0001.ppm\n"
        "  %s --jpg /home/petalinux/fivek_0001.jpg\n"
        "  %s --dng /home/petalinux/fivek_0001.dng\n"
        "  %s --video /home/petalinux/FourPeople_1280x720_60.webm "
        "--frames 10\n",
        program_name,
        program_name,
        program_name,
        program_name,
        program_name,
        program_name,
        program_name,
        program_name,
        program_name,
        program_name);
}


/* =========================================================
 * Main
 * =========================================================
 */

int main(int argc, char *argv[])
{
    int dma_fd = -1;
    int mem_fd = -1;
    int ret;
    int exit_code = 1;
    int video_mode = 0;
    struct cnn_dma_info dma_info;
    struct image_source image;
    struct video_decoder decoder;
    volatile uint8_t *cnn_regs = MAP_FAILED;
    uint8_t *dma_buffer = MAP_FAILED;
    uint32_t *dma_pixels;
    uint32_t frame_limit = 1U;
    uint32_t processed_frames = 0U;
    uint32_t first_width = 0U;
    uint32_t first_height = 0U;
    char *endptr;
    unsigned long parsed_frames;
    char log_path[512];
    FILE *log_file = NULL;

    memset(&dma_info, 0, sizeof(dma_info));
    memset(&image, 0, sizeof(image));
    memset(&decoder, 0, sizeof(decoder));
    decoder.child_pid = -1;

    if (argc == 1)
    {
        prepare_default_image(&image);
    }
    else if (argc == 3 && strcmp(argv[1], "--ppm") == 0)
    {
        ret = load_ppm_p6(argv[2], &image);
        if (ret)
            goto source_error;
    }
    else if (argc == 3 &&
             (strcmp(argv[1], "--jpg") == 0 ||
              strcmp(argv[1], "--jpeg") == 0))
    {
        ret = load_jpeg(argv[2], &image);
        if (ret)
            goto source_error;
    }
    else if (argc == 3 && strcmp(argv[1], "--dng") == 0)
    {
        ret = load_dng(argv[2], &image);
        if (ret)
            goto source_error;
    }
    else if (argc == 5 &&
             strcmp(argv[1], "--video") == 0 &&
             strcmp(argv[3], "--frames") == 0)
    {
        errno = 0;
        endptr = NULL;
        parsed_frames = strtoul(argv[4], &endptr, 10);

        if (errno != 0 || !endptr || *endptr != '\0' ||
            parsed_frames == 0UL || parsed_frames > UINT32_MAX)
        {
            fprintf(stderr, "ERROR: invalid --frames value: %s\n", argv[4]);
            return 1;
        }

        frame_limit = (uint32_t)parsed_frames;
        video_mode = 1;

        ret = video_decoder_open(&decoder, argv[2], frame_limit);
        if (ret)
        {
            fprintf(stderr, "ERROR: cannot start ffmpeg: %s (%d)\n",
                    strerror(-ret), ret);
            return 1;
        }

        ret = video_decoder_read_frame(&decoder, &image);
        if (ret)
        {
            fprintf(stderr, "ERROR: cannot decode first video frame (%d)\n", ret);
            (void)video_decoder_close(&decoder);
            return 1;
        }
    }
    else
    {
        print_usage(argv[0]);
        return 1;
    }

    log_file = create_log_file(log_path, sizeof(log_path));
    if (!log_file)
    {
        fprintf(stderr, "ERROR: failed to create CNN log file\n");
        goto cleanup;
    }

    log_printf(log_file,
               "============================================================\n"
               " Adaptive Local Dimming CNN - Sequential Frame Test\n"
               "============================================================\n"
               "Mode        : %s\n"
               "Frame limit : %u\n"
               "Reset policy: one SOFT_RESET before all frames\n"
               "Log path    : %s\n",
               video_mode ? "video" : "single image",
               frame_limit,
               log_path);

    dma_fd = open(CNN_DMA_DEVICE, O_RDWR);
    if (dma_fd < 0)
    {
        log_printf(log_file, "ERROR: open(%s) failed: %s\n",
                   CNN_DMA_DEVICE, strerror(errno));
        goto cleanup;
    }

    if (ioctl(dma_fd, CNN_DMA_GET_INFO, &dma_info) < 0)
    {
        log_printf(log_file, "ERROR: GET_INFO failed: %s\n", strerror(errno));
        goto cleanup;
    }

    log_printf(log_file,
               "DMA buffer size=%u max transfer=%u\n",
               dma_info.buffer_size,
               dma_info.max_transfer_size);

    dma_buffer = mmap(NULL,
                      dma_info.buffer_size,
                      PROT_READ | PROT_WRITE,
                      MAP_SHARED,
                      dma_fd,
                      0);
    if (dma_buffer == MAP_FAILED)
    {
        log_printf(log_file, "ERROR: DMA mmap failed: %s\n", strerror(errno));
        goto cleanup;
    }
    dma_pixels = (uint32_t *)dma_buffer;

    mem_fd = open(DEV_MEM_DEVICE, O_RDWR | O_SYNC);
    if (mem_fd < 0)
    {
        log_printf(log_file, "ERROR: open(%s) failed: %s\n",
                   DEV_MEM_DEVICE, strerror(errno));
        goto cleanup;
    }

    cnn_regs = mmap(NULL,
                    CNN_MAP_SIZE,
                    PROT_READ | PROT_WRITE,
                    MAP_SHARED,
                    mem_fd,
                    (off_t)CNN_BASE_ADDR);
    if (cnn_regs == MAP_FAILED)
    {
        log_printf(log_file, "ERROR: CNN register mmap failed: %s\n",
                   strerror(errno));
        goto cleanup;
    }

    cnn_soft_reset(cnn_regs);

    if (cnn_read_reg(cnn_regs, CNN_REG_FRAME_COUNT) != 0U)
    {
        log_printf(log_file, "ERROR: FRAME_COUNT did not clear after reset\n");
        goto cleanup;
    }

    first_width = image.width;
    first_height = image.height;

    while (processed_frames < frame_limit)
    {
        if (image.width != first_width || image.height != first_height)
        {
            log_printf(log_file,
                       "ERROR: frame %u resolution changed from %ux%u to %ux%u\n",
                       processed_frames,
                       first_width,
                       first_height,
                       image.width,
                       image.height);
            goto cleanup;
        }

        ret = process_one_frame(dma_fd,
                                &dma_info,
                                dma_pixels,
                                cnn_regs,
                                &image,
                                processed_frames,
                                processed_frames + 1U,
                                log_file);
        if (ret)
            goto cleanup;

        processed_frames++;
        release_image(&image);

        if (!video_mode || processed_frames >= frame_limit)
            break;

        ret = video_decoder_read_frame(&decoder, &image);
        if (ret)
        {
            log_printf(log_file,
                       "ERROR: video ended after %u of %u requested frames (%d)\n",
                       processed_frames,
                       frame_limit,
                       ret);
            goto cleanup;
        }
    }

    if (video_mode)
    {
        ret = video_decoder_close(&decoder);
        if (ret)
        {
            log_printf(log_file, "ERROR: ffmpeg exited unsuccessfully (%d)\n", ret);
            goto cleanup;
        }
    }

    log_printf(log_file,
               "\n============================================================\n"
               " TEST PASS: %u frame(s), final FRAME_COUNT=%u\n"
               "============================================================\n",
               processed_frames,
               cnn_read_reg(cnn_regs, CNN_REG_FRAME_COUNT));
    exit_code = 0;
    goto cleanup;

source_error:
    fprintf(stderr, "ERROR: failed to load input: %s (%d)\n",
            strerror(-ret), ret);

cleanup:
    release_image(&image);

    if (video_mode && decoder.child_pid > 0)
        (void)video_decoder_close(&decoder);

    if (cnn_regs != MAP_FAILED)
        munmap((void *)cnn_regs, CNN_MAP_SIZE);

    if (mem_fd >= 0)
        close(mem_fd);

    if (dma_buffer != MAP_FAILED)
        munmap(dma_buffer, dma_info.buffer_size);

    if (dma_fd >= 0)
        close(dma_fd);

    if (log_file)
    {
        if (exit_code != 0)
            log_printf(log_file, "\nTEST FAILED after %u frame(s)\n", processed_frames);
        fclose(log_file);
    }

    return exit_code;
}
