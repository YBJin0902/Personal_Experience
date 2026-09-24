from PIL import Image
import numpy as np
import csv

IMAGE_PATH = "input_image/fivek_0001.dng"

ZONE_W = 24
ZONE_H = 8

img = Image.open(IMAGE_PATH).convert("RGB")

rgb = np.asarray(img, dtype=np.int64)

height, width, _ = rgb.shape

print("=" * 70)
print("Adaptive Zone CNN - Integer Preprocessing Golden")
print("=" * 70)
print("Width :", width)
print("Height:", height)
print()

# ============================================================
# RGB → Y
# RTL bit-equivalent:
#
# Y = (77R + 150G + 29B + 128) >> 8
# ============================================================

r = rgb[:, :, 0]
g = rgb[:, :, 1]
b = rgb[:, :, 2]

y8 = (
    77 * r
    + 150 * g
    + 29 * b
    + 128
) >> 8

y8 = np.clip(
    y8,
    0,
    255
).astype(np.int64)


features = []


def round_half_up(num, den):
    return (2 * num + den) // (2 * den)


for zy in range(ZONE_H):

    y_start = (zy * height) // ZONE_H
    y_end   = ((zy + 1) * height) // ZONE_H

    for zx in range(ZONE_W):

        x_start = (zx * width) // ZONE_W
        x_end   = ((zx + 1) * width) // ZONE_W

        zone = y8[
            y_start:y_end,
            x_start:x_end
        ].reshape(-1)

        n = len(zone)

        if n == 0:
            mean_u8 = 0
            max_u8  = 0
            var_u8  = 0

        else:

            s1 = int(np.sum(zone))
            s2 = int(np.sum(zone * zone))

            # ------------------------------------------------
            # Mean
            # round_half_up(S1 / N)
            # ------------------------------------------------

            mean_u8 = round_half_up(
                s1,
                n
            )

            # ------------------------------------------------
            # Max
            # ------------------------------------------------

            max_u8 = int(np.max(zone))

            # ------------------------------------------------
            # Variance
            #
            # num = N*S2 - S1^2
            # den = N^2 * 255
            #
            # round_half_up
            # ------------------------------------------------

            var_num = (
                n * s2
                - s1 * s1
            )

            var_den = (
                n * n * 255
            )

            if var_num <= 0:
                var_u8 = 0
            else:
                var_u8 = round_half_up(
                    var_num,
                    var_den
                )

            mean_u8 = min(
                max(mean_u8, 0),
                255
            )

            max_u8 = min(
                max(max_u8, 0),
                255
            )

            var_u8 = min(
                max(var_u8, 0),
                255
            )

        zone_id = (
            zy * ZONE_W
            + zx
        )

        features.append([
            zone_id,
            zx,
            zy,
            mean_u8,
            max_u8,
            var_u8
        ])


with open(
    "host_preprocess_features.csv",
    "w",
    newline=""
) as f:

    writer = csv.writer(f)

    writer.writerow([
        "zone_id",
        "zone_x",
        "zone_y",
        "mean",
        "max",
        "variance"
    ])

    writer.writerows(features)


print(
    "Generated host_preprocess_features.csv"
)

print()
print("First 10 zones:")

for row in features[:10]:
    print(row)