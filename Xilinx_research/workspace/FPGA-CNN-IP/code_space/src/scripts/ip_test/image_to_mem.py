from PIL import Image
import argparse
import os


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--image",
        default="./input_image/fivek_0001.dng",
        help="Input PNG/JPG/BMP image"
    )

    parser.add_argument(
        "--output",
        default="output_mem/image_rgb888.mem",
        help="Output memory file"
    )

    parser.add_argument(
        "--resize-width",
        type=int,
        default=None
    )

    parser.add_argument(
        "--resize-height",
        type=int,
        default=None
    )

    args = parser.parse_args()

    img = Image.open(args.image).convert("RGB")

    if args.resize_width is not None and args.resize_height is not None:
        img = img.resize(
            (args.resize_width, args.resize_height),
            Image.Resampling.BILINEAR
        )

    width, height = img.size

    print("=" * 60)
    print("Adaptive Zone CNN - Image to AXIS Memory")
    print("=" * 60)
    print(f"Input image : {args.image}")
    print(f"Resolution  : {width} x {height}")
    print(f"Pixel count : {width * height}")
    print(f"Output      : {args.output}")
    print()

    with open(args.output, "w") as f:
        for y in range(height):
            for x in range(width):
                r, g, b = img.getpixel((x, y))

                word = (
                    (0x00 << 24) |
                    (r << 16) |
                    (g << 8) |
                    b
                )

                f.write(f"{word:08X}\n")

    print("Done.")
    print()
    print("Testbench parameters:")
    print(f"IMAGE_WIDTH  = {width}")
    print(f"IMAGE_HEIGHT = {height}")
    print(f"PIXEL_COUNT  = {width * height}")


if __name__ == "__main__":
    main()