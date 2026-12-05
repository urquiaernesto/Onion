#![forbid(unsafe_code)]

use frames::{Dump, Image};

// A framebuffer pixel as the device stores it: blue, green, red, alpha.
fn bgra(r: u8, g: u8, b: u8) -> [u8; 4] {
    [b, g, r, 0xff]
}

#[test]
fn a_dump_is_read_as_bgra_rotated_by_half_a_turn() {
    // Two rows of two pixels, each row padded to a stride of 12 bytes.
    let mut raw = Vec::new();
    raw.extend(bgra(1, 2, 3));
    raw.extend(bgra(4, 5, 6));
    raw.extend([9; 4]);
    raw.extend(bgra(7, 8, 9));
    raw.extend(bgra(10, 11, 12));
    raw.extend([9; 4]);

    let image = Dump {
        width: 2,
        height: 2,
        stride: 12,
    }
    .read(&raw)
    .unwrap();

    assert_eq!(
        image,
        Image::from_pixels(2, 2, vec![[10, 11, 12], [7, 8, 9], [4, 5, 6], [1, 2, 3]])
    );
}

#[test]
fn a_dump_shorter_than_its_rows_is_refused() {
    let error = Dump {
        width: 2,
        height: 2,
        stride: 8,
    }
    .read(&[0; 15])
    .unwrap_err();

    assert_eq!(error.0, "a dump of 15 bytes, where 2 rows of 8 need 16");
}

#[test]
fn a_stride_narrower_than_a_row_is_refused() {
    assert!(
        Dump {
            width: 2,
            height: 1,
            stride: 7
        }
        .read(&[0; 8])
        .is_err()
    );
}

#[test]
fn an_image_comes_back_the_same_from_its_png() {
    let image = Image::from_pixels(3, 1, vec![[0, 0, 0], [255, 128, 1], [7, 7, 7]]);

    let png = image.write_png().unwrap();

    assert_eq!(&png[1..4], b"PNG");
    assert_eq!(Image::read_png(&png).unwrap(), image);
}

#[test]
fn something_that_is_not_a_png_is_refused() {
    assert!(Image::read_png(b"not a png").is_err());
}
