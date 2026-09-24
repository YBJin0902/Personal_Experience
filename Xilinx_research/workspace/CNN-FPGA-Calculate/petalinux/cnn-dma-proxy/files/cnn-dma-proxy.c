#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/init.h>
#include <linux/platform_device.h>
#include <linux/of.h>
#include <linux/of_device.h>

#include <linux/dmaengine.h>
#include <linux/dma-mapping.h>

#include <linux/fs.h>
#include <linux/cdev.h>
#include <linux/device.h>

#include <linux/uaccess.h>
#include <linux/mm.h>

#include <linux/completion.h>
#include <linux/jiffies.h>
#include <linux/mutex.h>


/* =========================================================
 * Driver Configuration
 * =========================================================
 */

#define DRIVER_NAME "cnn-dma-proxy"
#define DEVICE_NAME "cnn_dma"

/*
 * Coherent DMA buffer size
 *
 * 64 MiB is large enough for the current FiveK test image:
 *
 * 4272 x 2848 x 4
 * = 48,666,624 bytes
 *
 * It is also below the 26-bit AXI DMA single-transfer limit.
 *
 * NOTE:
 * dma_alloc_coherent() needs a sufficiently large contiguous
 * coherent/CMA region. If this allocation fails at probe time,
 * increase Linux CMA, for example with cma=128M, or reserve a
 * dedicated DMA memory region.
 */
#define CNN_DMA_BUFFER_SIZE \
    (64U * 1024U * 1024U)

/*
 * AXI DMA Buffer Length Register width.
 *
 * This MUST match the Vivado AXI DMA configuration and the
 * device-tree xlnx,sg-length-width property.
 *
 * 26 bits:
 *
 * 2^26 - 1 = 67,108,863 bytes
 */
#define CNN_DMA_LENGTH_WIDTH 26U

#define CNN_DMA_MAX_TRANSFER_SIZE \
    ((1U << CNN_DMA_LENGTH_WIDTH) - 1U)

/*
 * Default DMA transfer timeout.
 *
 * Large image transfers can take longer than the original
 * 47x15 bring-up transfer, so use a more relaxed default.
 */
#define CNN_DMA_DEFAULT_TIMEOUT_MS 10000U


/* =========================================================
 * IOCTL Definitions
 * =========================================================
 */

#define CNN_DMA_IOC_MAGIC 'C'


/* ---------------------------------------------------------
 * GET_INFO
 * ---------------------------------------------------------
 */

struct cnn_dma_info
{
    /*
     * Total coherent DMA buffer size.
     */
    __u32 buffer_size;

    /*
     * Current maximum single DMA transfer size.
     */
    __u32 max_transfer_size;

    /*
     * DMA address.
     *
     * Mainly exposed for debugging.
     * User space should NOT directly control AXI DMA
     * registers with this address.
     */
    __u64 dma_handle;
};

#define CNN_DMA_GET_INFO \
    _IOR( \
        CNN_DMA_IOC_MAGIC, \
        0x01, \
        struct cnn_dma_info \
    )


/* ---------------------------------------------------------
 * START
 * ---------------------------------------------------------
 */

struct cnn_dma_transfer
{
    /*
     * Number of bytes to send through AXI DMA MM2S.
     *
     * The transfer must fit both:
     *
     * 1. CNN_DMA_BUFFER_SIZE
     * 2. CNN_DMA_MAX_TRANSFER_SIZE
     *
     * With the current 26-bit AXI DMA setting the maximum
     * single transfer is 67,108,863 bytes.
     */
    __u32 length;

    /*
     * DMA timeout.
     *
     * 0 means use CNN_DMA_DEFAULT_TIMEOUT_MS.
     */
    __u32 timeout_ms;
};

#define CNN_DMA_START \
    _IOW( \
        CNN_DMA_IOC_MAGIC, \
        0x02, \
        struct cnn_dma_transfer \
    )


/* ---------------------------------------------------------
 * GET_STATUS
 * ---------------------------------------------------------
 */

enum cnn_dma_state
{
    CNN_DMA_STATE_IDLE = 0,
    CNN_DMA_STATE_BUSY = 1,
    CNN_DMA_STATE_DONE = 2,
    CNN_DMA_STATE_ERROR = 3,
};

struct cnn_dma_status
{
    /*
     * enum cnn_dma_state
     */
    __u32 state;

    /*
     * Last Linux error code.
     *
     * Examples:
     *
     *  0            Success
     * -ETIMEDOUT    DMA timeout
     * -EIO          DMA submit/preparation error
     */
    __s32 error;

    /*
     * Length of the last requested DMA transfer.
     */
    __u32 length;

    /*
     * Reserved for future use.
     */
    __u32 reserved0;
};

#define CNN_DMA_GET_STATUS \
    _IOR( \
        CNN_DMA_IOC_MAGIC, \
        0x03, \
        struct cnn_dma_status \
    )


/* =========================================================
 * Driver Private Data
 * =========================================================
 */

struct cnn_dma_dev
{
    /*
     * Platform device
     */
    struct device *dev;

    /*
     * AXI DMA MM2S DMAEngine channel
     */
    struct dma_chan *tx_chan;

    /*
     * Coherent DMA buffer
     */
    void *dma_cpu_addr;
    dma_addr_t dma_handle;
    size_t dma_size;

    /*
     * DMA completion
     */
    struct completion tx_completion;

    /*
     * Protect START from multiple simultaneous transfers
     */
    struct mutex transfer_lock;

    /*
     * Current / last transfer state
     */
    enum cnn_dma_state state;
    int last_error;
    size_t last_length;

    /*
     * Character device
     */
    dev_t devt;
    struct cdev cdev;
    struct class *class;
    struct device *char_device;
};


/* =========================================================
 * DMA Callback
 * =========================================================
 */

static void cnn_dma_tx_callback(void *param)
{
    struct cnn_dma_dev *cnn_dma;

    cnn_dma = param;

    if (!cnn_dma)
    {
        return;
    }

    /*
     * AXI DMA MM2S transfer has completed.
     */
    WRITE_ONCE(
        cnn_dma->state,
        CNN_DMA_STATE_DONE
    );

    WRITE_ONCE(
        cnn_dma->last_error,
        0
    );

    /*
     * Wake up the ioctl thread waiting in
     * wait_for_completion_timeout().
     */
    complete(
        &cnn_dma->tx_completion
    );

    dev_info(
        cnn_dma->dev,
        "DMA TX completion callback\n"
    );
}


/* =========================================================
 * Character Device Open
 * =========================================================
 */

static int cnn_dma_open(struct inode *inode, struct file *file)
{
    struct cnn_dma_dev *cnn_dma;

    cnn_dma = container_of(
        inode->i_cdev,
        struct cnn_dma_dev,
        cdev
    );

    if (!cnn_dma)
    {
        return -ENODEV;
    }

    /*
     * Save private driver pointer.
     *
     * mmap() and ioctl() will use this.
     */
    file->private_data = cnn_dma;

    dev_info(
        cnn_dma->dev,
        "device opened\n"
    );

    return 0;
}


/* =========================================================
 * Character Device Release
 * =========================================================
 */

static int cnn_dma_release(struct inode *inode, struct file *file)
{
    struct cnn_dma_dev *cnn_dma;

    cnn_dma = file->private_data;

    if (cnn_dma)
    {
        dev_info(
            cnn_dma->dev,
            "device closed\n"
        );
    }

    return 0;
}


/* =========================================================
 * mmap
 *
 * Map coherent DMA buffer into user space.
 *
 * User:
 *
 * mmap(
 *     NULL,
 *     buffer_size,
 *     PROT_READ | PROT_WRITE,
 *     MAP_SHARED,
 *     fd,
 *     0
 * );
 *
 * =========================================================
 */

static int cnn_dma_mmap(struct file *file, struct vm_area_struct *vma)
{
    struct cnn_dma_dev *cnn_dma;
    unsigned long requested_size;
    int ret;

    cnn_dma = file->private_data;

    if (!cnn_dma)
    {
        return -ENODEV;
    }

    requested_size =
        vma->vm_end -
        vma->vm_start;

    if (requested_size == 0)
    {
        dev_err(
            cnn_dma->dev,
            "mmap requested size is zero\n"
        );

        return -EINVAL;
    }

    if (requested_size > cnn_dma->dma_size)
    {
        dev_err(
            cnn_dma->dev,
            "mmap size too large: requested=%lu max=%zu\n",
            requested_size,
            cnn_dma->dma_size
        );

        return -EINVAL;
    }

    /*
     * Only offset 0 is supported.
     *
     * The complete DMA buffer starts at mmap offset 0.
     */
    if (vma->vm_pgoff != 0)
    {
        dev_err(
            cnn_dma->dev,
            "mmap offset must be 0\n"
        );

        return -EINVAL;
    }

    ret = dma_mmap_coherent(
        cnn_dma->dev,
        vma,
        cnn_dma->dma_cpu_addr,
        cnn_dma->dma_handle,
        cnn_dma->dma_size
    );

    if (ret)
    {
        dev_err(
            cnn_dma->dev,
            "dma_mmap_coherent failed: %d\n",
            ret
        );

        return ret;
    }

    dev_info(
        cnn_dma->dev,
        "DMA buffer mmap successful: %lu bytes\n",
        requested_size
    );

    return 0;
}


/* =========================================================
 * IOCTL
 * =========================================================
 */

static long cnn_dma_ioctl(
    struct file *file,
    unsigned int cmd,
    unsigned long arg
)
{
    struct cnn_dma_dev *cnn_dma;

    cnn_dma = file->private_data;

    if (!cnn_dma)
    {
        return -ENODEV;
    }

    switch (cmd)
    {
        /* =================================================
         * GET_INFO
         * =================================================
         */
        case CNN_DMA_GET_INFO:
        {
            struct cnn_dma_info info;

            memset(
                &info,
                0,
                sizeof(info)
            );

            info.buffer_size =
                (__u32)cnn_dma->dma_size;

            info.max_transfer_size =
                CNN_DMA_MAX_TRANSFER_SIZE;

            info.dma_handle =
                (__u64)cnn_dma->dma_handle;

            if (copy_to_user(
                    (void __user *)arg,
                    &info,
                    sizeof(info)
                ))
            {
                dev_err(
                    cnn_dma->dev,
                    "GET_INFO copy_to_user failed\n"
                );

                return -EFAULT;
            }

            dev_info(
                cnn_dma->dev,
                "GET_INFO: buffer=%u max_transfer=%u dma_handle=%pad\n",
                info.buffer_size,
                info.max_transfer_size,
                &cnn_dma->dma_handle
            );

            return 0;
        }


        /* =================================================
         * START DMA MM2S
         * =================================================
         */
        case CNN_DMA_START:
        {
            struct cnn_dma_transfer transfer;

            struct dma_async_tx_descriptor *desc;

            dma_cookie_t cookie;

            unsigned long timeout;
            unsigned long wait_ret;

            int ret;

            if (copy_from_user(
                    &transfer,
                    (void __user *)arg,
                    sizeof(transfer)
                ))
            {
                dev_err(
                    cnn_dma->dev,
                    "START copy_from_user failed\n"
                );

                return -EFAULT;
            }

            /*
             * Validate length.
             */
            if (transfer.length == 0)
            {
                dev_err(
                    cnn_dma->dev,
                    "DMA transfer length cannot be zero\n"
                );

                return -EINVAL;
            }

            /*
             * Buffer boundary protection.
             */
            if (transfer.length > cnn_dma->dma_size)
            {
                dev_err(
                    cnn_dma->dev,
                    "DMA length exceeds coherent buffer: %u > %zu\n",
                    transfer.length,
                    cnn_dma->dma_size
                );

                return -EINVAL;
            }

            /*
             * AXI DMA Buffer Length Register limitation.
             *
             * Simple MM2S mode must transmit the complete frame
             * in one descriptor so TLAST is generated only at the
             * end of the image.
             */
            if (transfer.length > CNN_DMA_MAX_TRANSFER_SIZE)
            {
                dev_err(
                    cnn_dma->dev,
                    "DMA length exceeds current AXI DMA limit: %u > %u\n",
                    transfer.length,
                    CNN_DMA_MAX_TRANSFER_SIZE
                );

                return -EINVAL;
            }

            /*
             * Only allow one transfer at a time.
             */
            ret = mutex_lock_interruptible(
                &cnn_dma->transfer_lock
            );

            if (ret)
            {
                return ret;
            }

            /*
             * Extra protection in case state is BUSY.
             */
            if (READ_ONCE(cnn_dma->state) ==
                CNN_DMA_STATE_BUSY)
            {
                mutex_unlock(
                    &cnn_dma->transfer_lock
                );

                return -EBUSY;
            }

            /*
             * Reset completion object.
             */
            reinit_completion(
                &cnn_dma->tx_completion
            );

            WRITE_ONCE(
                cnn_dma->state,
                CNN_DMA_STATE_BUSY
            );

            WRITE_ONCE(
                cnn_dma->last_error,
                0
            );

            cnn_dma->last_length =
                transfer.length;

            dev_info(
                cnn_dma->dev,
                "DMA TX start: length=%u bytes\n",
                transfer.length
            );

            /*
             * Prepare:
             *
             * coherent DDR buffer
             *        ↓
             * AXI DMA MM2S
             *        ↓
             * AXI4-Stream
             *        ↓
             * CNN
             */
            desc = dmaengine_prep_slave_single(
                cnn_dma->tx_chan,
                cnn_dma->dma_handle,
                transfer.length,
                DMA_MEM_TO_DEV,
                DMA_PREP_INTERRUPT |
                DMA_CTRL_ACK
            );

            if (!desc)
            {
                WRITE_ONCE(
                    cnn_dma->state,
                    CNN_DMA_STATE_ERROR
                );

                WRITE_ONCE(
                    cnn_dma->last_error,
                    -EIO
                );

                dev_err(
                    cnn_dma->dev,
                    "dmaengine_prep_slave_single failed\n"
                );

                mutex_unlock(
                    &cnn_dma->transfer_lock
                );

                return -EIO;
            }

            /*
             * Completion callback.
             */
            desc->callback =
                cnn_dma_tx_callback;

            desc->callback_param =
                cnn_dma;

            /*
             * Submit descriptor to DMAEngine.
             */
            cookie = dmaengine_submit(
                desc
            );

            ret = dma_submit_error(
                cookie
            );

            if (ret)
            {
                WRITE_ONCE(
                    cnn_dma->state,
                    CNN_DMA_STATE_ERROR
                );

                WRITE_ONCE(
                    cnn_dma->last_error,
                    ret
                );

                dev_err(
                    cnn_dma->dev,
                    "dmaengine_submit failed: %d\n",
                    ret
                );

                mutex_unlock(
                    &cnn_dma->transfer_lock
                );

                return ret;
            }

            /*
             * Start AXI DMA transaction.
             */
            dma_async_issue_pending(
                cnn_dma->tx_chan
            );

            /*
             * Timeout = 0 means use default.
             */
            if (transfer.timeout_ms == 0)
            {
                transfer.timeout_ms =
                    CNN_DMA_DEFAULT_TIMEOUT_MS;
            }

            timeout = msecs_to_jiffies(
                transfer.timeout_ms
            );

            /*
             * Wait for MM2S interrupt callback.
             */
            wait_ret =
                wait_for_completion_timeout(
                    &cnn_dma->tx_completion,
                    timeout
                );

            if (wait_ret == 0)
            {
                /*
                 * Timeout.
                 *
                 * Stop current DMA transaction before
                 * releasing the userspace ioctl.
                 */
                dmaengine_terminate_sync(
                    cnn_dma->tx_chan
                );

                WRITE_ONCE(
                    cnn_dma->state,
                    CNN_DMA_STATE_ERROR
                );

                WRITE_ONCE(
                    cnn_dma->last_error,
                    -ETIMEDOUT
                );

                dev_err(
                    cnn_dma->dev,
                    "DMA TX timeout after %u ms\n",
                    transfer.timeout_ms
                );

                mutex_unlock(
                    &cnn_dma->transfer_lock
                );

                return -ETIMEDOUT;
            }

            /*
             * Callback has already set:
             *
             * state = DONE
             * error = 0
             */
            dev_info(
                cnn_dma->dev,
                "DMA TX successful: %u bytes\n",
                transfer.length
            );

            mutex_unlock(
                &cnn_dma->transfer_lock
            );

            return 0;
        }


        /* =================================================
         * GET_STATUS
         * =================================================
         */
        case CNN_DMA_GET_STATUS:
        {
            struct cnn_dma_status status;

            memset(
                &status,
                0,
                sizeof(status)
            );

            status.state =
                (__u32)READ_ONCE(
                    cnn_dma->state
                );

            status.error =
                (__s32)READ_ONCE(
                    cnn_dma->last_error
                );

            status.length =
                (__u32)cnn_dma->last_length;

            if (copy_to_user(
                    (void __user *)arg,
                    &status,
                    sizeof(status)
                ))
            {
                dev_err(
                    cnn_dma->dev,
                    "GET_STATUS copy_to_user failed\n"
                );

                return -EFAULT;
            }

            return 0;
        }


        /* =================================================
         * Unsupported IOCTL
         * =================================================
         */
        default:
        {
            dev_warn(
                cnn_dma->dev,
                "unsupported ioctl: 0x%x\n",
                cmd
            );

            return -ENOTTY;
        }
    }
}


/* =========================================================
 * File Operations
 * =========================================================
 */

static const struct file_operations cnn_dma_fops = {
    .owner = THIS_MODULE,
    .open = cnn_dma_open,
    .release = cnn_dma_release,
    .mmap = cnn_dma_mmap,
    .unlocked_ioctl = cnn_dma_ioctl,
};


/* =========================================================
 * Platform Driver Probe
 * =========================================================
 */

static int cnn_dma_probe(struct platform_device *pdev)
{
    struct cnn_dma_dev *cnn_dma;
    struct dma_device *dma_dev;

    int ret;

    dev_info(
        &pdev->dev,
        "probe started\n"
    );


    /* -----------------------------------------------------
     * Allocate driver private data
     * -----------------------------------------------------
     */

    cnn_dma = devm_kzalloc(
        &pdev->dev,
        sizeof(*cnn_dma),
        GFP_KERNEL
    );

    if (!cnn_dma)
    {
        return -ENOMEM;
    }

    cnn_dma->dev =
        &pdev->dev;


    /* -----------------------------------------------------
     * Initialize synchronization
     * -----------------------------------------------------
     */

    init_completion(
        &cnn_dma->tx_completion
    );

    mutex_init(
        &cnn_dma->transfer_lock
    );

    cnn_dma->state =
        CNN_DMA_STATE_IDLE;

    cnn_dma->last_error =
        0;

    cnn_dma->last_length =
        0;


    /* -----------------------------------------------------
     * Request AXI DMA MM2S Channel
     *
     * Device Tree:
     *
     * dmas = <&axi_dma_adaptive_cnn 0>;
     * dma-names = "tx";
     * -----------------------------------------------------
     */

    cnn_dma->tx_chan =
        dma_request_chan(
            &pdev->dev,
            "tx"
        );

    if (IS_ERR(cnn_dma->tx_chan))
    {
        ret =
            PTR_ERR(
                cnn_dma->tx_chan
            );

        cnn_dma->tx_chan =
            NULL;

        dev_err(
            &pdev->dev,
            "failed to request TX DMA channel: %d\n",
            ret
        );

        return ret;
    }

    dma_dev =
        cnn_dma->tx_chan->device;

    dev_info(
        &pdev->dev,
        "TX DMA channel acquired: %s\n",
        dma_chan_name(
            cnn_dma->tx_chan
        )
    );

    if (dma_dev &&
        dma_dev->dev)
    {
        dev_info(
            &pdev->dev,
            "DMA device = %s\n",
            dev_name(
                dma_dev->dev
            )
        );
    }


    /* -----------------------------------------------------
     * Allocate coherent DMA buffer
     * -----------------------------------------------------
     */

    cnn_dma->dma_size =
        CNN_DMA_BUFFER_SIZE;

    cnn_dma->dma_cpu_addr =
        dma_alloc_coherent(
            &pdev->dev,
            cnn_dma->dma_size,
            &cnn_dma->dma_handle,
            GFP_KERNEL
        );

    if (!cnn_dma->dma_cpu_addr)
    {
        dev_err(
            &pdev->dev,
            "failed to allocate coherent DMA buffer\n"
        );

        ret = -ENOMEM;

        goto err_release_dma_channel;
    }

    /*
     * Clear buffer for predictable initial state.
     */
    memset(
        cnn_dma->dma_cpu_addr,
        0,
        cnn_dma->dma_size
    );

    dev_info(
        &pdev->dev,
        "DMA buffer allocated\n"
    );

    dev_info(
        &pdev->dev,
        "DMA buffer size = %zu bytes\n",
        cnn_dma->dma_size
    );

    dev_info(
        &pdev->dev,
        "DMA buffer length width = %u bits\n",
        CNN_DMA_LENGTH_WIDTH
    );

    dev_info(
        &pdev->dev,
        "DMA max single transfer = %u bytes\n",
        CNN_DMA_MAX_TRANSFER_SIZE
    );

    dev_info(
        &pdev->dev,
        "DMA handle = %pad\n",
        &cnn_dma->dma_handle
    );


    /* -----------------------------------------------------
     * Allocate Character Device Number
     * -----------------------------------------------------
     */

    ret = alloc_chrdev_region(
        &cnn_dma->devt,
        0,
        1,
        DEVICE_NAME
    );

    if (ret)
    {
        dev_err(
            &pdev->dev,
            "alloc_chrdev_region failed: %d\n",
            ret
        );

        goto err_free_dma_buffer;
    }


    /* -----------------------------------------------------
     * Character Device
     * -----------------------------------------------------
     */

    cdev_init(
        &cnn_dma->cdev,
        &cnn_dma_fops
    );

    cnn_dma->cdev.owner =
        THIS_MODULE;

    ret = cdev_add(
        &cnn_dma->cdev,
        cnn_dma->devt,
        1
    );

    if (ret)
    {
        dev_err(
            &pdev->dev,
            "cdev_add failed: %d\n",
            ret
        );

        goto err_unregister_chrdev;
    }


    /* -----------------------------------------------------
     * Device Class
     *
     * Linux 6.1 / PetaLinux 2023.1 API
     * -----------------------------------------------------
     */

    cnn_dma->class =
        class_create(
            THIS_MODULE,
            DEVICE_NAME
        );

    if (IS_ERR(cnn_dma->class))
    {
        ret =
            PTR_ERR(
                cnn_dma->class
            );

        cnn_dma->class =
            NULL;

        dev_err(
            &pdev->dev,
            "class_create failed: %d\n",
            ret
        );

        goto err_del_cdev;
    }


    /* -----------------------------------------------------
     * Create /dev/cnn_dma
     * -----------------------------------------------------
     */

    cnn_dma->char_device =
        device_create(
            cnn_dma->class,
            &pdev->dev,
            cnn_dma->devt,
            NULL,
            DEVICE_NAME
        );

    if (IS_ERR(cnn_dma->char_device))
    {
        ret =
            PTR_ERR(
                cnn_dma->char_device
            );

        cnn_dma->char_device =
            NULL;

        dev_err(
            &pdev->dev,
            "device_create failed: %d\n",
            ret
        );

        goto err_destroy_class;
    }


    /* -----------------------------------------------------
     * Save Driver Data
     * -----------------------------------------------------
     */

    platform_set_drvdata(
        pdev,
        cnn_dma
    );


    /* -----------------------------------------------------
     * Probe Complete
     * -----------------------------------------------------
     */

    dev_info(
        &pdev->dev,
        "/dev/%s registered: major=%u minor=%u\n",
        DEVICE_NAME,
        MAJOR(cnn_dma->devt),
        MINOR(cnn_dma->devt)
    );

    dev_info(
        &pdev->dev,
        "probe successful\n"
    );

    return 0;


/* =========================================================
 * Probe Error Cleanup
 * =========================================================
 */

err_destroy_class:

    class_destroy(
        cnn_dma->class
    );

    cnn_dma->class =
        NULL;


err_del_cdev:

    cdev_del(
        &cnn_dma->cdev
    );


err_unregister_chrdev:

    unregister_chrdev_region(
        cnn_dma->devt,
        1
    );


err_free_dma_buffer:

    dma_free_coherent(
        &pdev->dev,
        cnn_dma->dma_size,
        cnn_dma->dma_cpu_addr,
        cnn_dma->dma_handle
    );

    cnn_dma->dma_cpu_addr =
        NULL;


err_release_dma_channel:

    dma_release_channel(
        cnn_dma->tx_chan
    );

    cnn_dma->tx_chan =
        NULL;

    return ret;
}


/* =========================================================
 * Platform Driver Remove
 * =========================================================
 */

static int cnn_dma_remove(struct platform_device *pdev)
{
    struct cnn_dma_dev *cnn_dma;

    cnn_dma =
        platform_get_drvdata(
            pdev
        );

    dev_info(
        &pdev->dev,
        "remove started\n"
    );

    if (!cnn_dma)
    {
        return 0;
    }


    /* -----------------------------------------------------
     * Remove /dev/cnn_dma
     * -----------------------------------------------------
     */

    if (cnn_dma->char_device)
    {
        device_destroy(
            cnn_dma->class,
            cnn_dma->devt
        );

        cnn_dma->char_device =
            NULL;
    }

    if (cnn_dma->class)
    {
        class_destroy(
            cnn_dma->class
        );

        cnn_dma->class =
            NULL;
    }

    cdev_del(
        &cnn_dma->cdev
    );

    unregister_chrdev_region(
        cnn_dma->devt,
        1
    );

    dev_info(
        &pdev->dev,
        "character device removed\n"
    );


    /* -----------------------------------------------------
     * Stop any DMA transaction
     * -----------------------------------------------------
     */

    if (cnn_dma->tx_chan)
    {
        dmaengine_terminate_sync(
            cnn_dma->tx_chan
        );

        dev_info(
            &pdev->dev,
            "DMA channel terminated\n"
        );
    }


    /* -----------------------------------------------------
     * Free DMA Buffer
     * -----------------------------------------------------
     */

    if (cnn_dma->dma_cpu_addr)
    {
        dma_free_coherent(
            &pdev->dev,
            cnn_dma->dma_size,
            cnn_dma->dma_cpu_addr,
            cnn_dma->dma_handle
        );

        cnn_dma->dma_cpu_addr =
            NULL;

        dev_info(
            &pdev->dev,
            "DMA buffer released\n"
        );
    }


    /* -----------------------------------------------------
     * Release DMA Channel
     * -----------------------------------------------------
     */

    if (cnn_dma->tx_chan)
    {
        dma_release_channel(
            cnn_dma->tx_chan
        );

        cnn_dma->tx_chan =
            NULL;

        dev_info(
            &pdev->dev,
            "TX DMA channel released\n"
        );
    }


    dev_info(
        &pdev->dev,
        "remove completed\n"
    );

    return 0;
}


/* =========================================================
 * Device Tree Match
 * =========================================================
 */

static const struct of_device_id cnn_dma_of_match[] = {
    {
        .compatible = "custom,cnn-dma-proxy",
    },
    { }
};

MODULE_DEVICE_TABLE(
    of,
    cnn_dma_of_match
);


/* =========================================================
 * Platform Driver
 * =========================================================
 */

static struct platform_driver cnn_dma_driver = {
    .probe = cnn_dma_probe,
    .remove = cnn_dma_remove,

    .driver = {
        .name = DRIVER_NAME,
        .of_match_table = cnn_dma_of_match,
    },
};


/* =========================================================
 * Module Registration
 * =========================================================
 */

module_platform_driver(
    cnn_dma_driver
);


/* =========================================================
 * Module Information
 * =========================================================
 */

MODULE_LICENSE("GPL");

MODULE_AUTHOR(
    "Adaptive Zone CNN Project"
);

MODULE_DESCRIPTION(
    "Adaptive Zone CNN AXI DMA MM2S Proxy Driver"
);

MODULE_VERSION("2.0");