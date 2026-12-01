#![forbid(unsafe_code)]

use frames::{Image, Rect, compare};

fn grey(width: u32, height: u32, level: u8) -> Image {
    Image::from_pixels(width, height, vec![[level; 3]; (width * height) as usize])
}

fn with(image: &Image, x: u32, y: u32, pixel: [u8; 3]) -> Image {
    let mut pixels = Vec::new();
    for py in 0..image.height() {
        for px in 0..image.width() {
            pixels.push(if (px, py) == (x, y) {
                pixel
            } else {
                image.pixel(px, py)
            });
        }
    }
    Image::from_pixels(image.width(), image.height(), pixels)
}

#[test]
fn identical_frames_have_no_differing_pixel() {
    let a = grey(4, 3, 50);

    let result = compare(&a, &a.clone(), 0, &[]).unwrap();

    assert_eq!(
        (result.differing, result.largest, result.bounds),
        (0, 0, None)
    );
}

#[test]
fn a_difference_within_the_tolerance_of_each_channel_does_not_count() {
    let a = grey(4, 3, 50);
    let b = with(&a, 1, 1, [51, 49, 51]);

    let result = compare(&a, &b, 1, &[]).unwrap();

    assert_eq!((result.differing, result.largest), (0, 1));
}

#[test]
fn one_channel_past_the_tolerance_makes_the_pixel_differ() {
    let a = grey(4, 3, 50);
    let b = with(&with(&a, 1, 1, [50, 52, 50]), 3, 2, [60, 50, 50]);

    let result = compare(&a, &b, 1, &[]).unwrap();

    assert_eq!(result.differing, 2);
    assert_eq!(result.largest, 10);
    assert_eq!(
        result.bounds,
        Some(Rect {
            x: 1,
            y: 1,
            width: 3,
            height: 2
        })
    );
    assert_eq!(result.map.pixel(1, 1), [255; 3]);
    assert_eq!(result.map.pixel(0, 0), [0; 3]);
}

#[test]
fn a_masked_region_is_not_compared() {
    let a = grey(4, 3, 50);
    let b = with(&a, 2, 1, [200, 0, 0]);

    let result = compare(
        &a,
        &b,
        0,
        &[Rect {
            x: 2,
            y: 0,
            width: 2,
            height: 2,
        }],
    )
    .unwrap();

    assert_eq!((result.differing, result.largest), (0, 0));
    assert_eq!(result.map.pixel(2, 1), [128; 3]);
}

#[test]
fn frames_of_different_sizes_are_refused() {
    assert!(compare(&grey(4, 3, 0), &grey(3, 4, 0), 0, &[]).is_err());
}

#[test]
fn masks_are_read_one_per_line_skipping_comments() {
    let masks = Rect::parse_list("# the title\n10, 20, 300, 40\n\n0,440,640,40\n").unwrap();

    assert_eq!(
        masks,
        [
            Rect {
                x: 10,
                y: 20,
                width: 300,
                height: 40
            },
            Rect {
                x: 0,
                y: 440,
                width: 640,
                height: 40
            }
        ]
    );
}

#[test]
fn a_mask_that_is_not_four_numbers_is_refused() {
    assert!(Rect::parse("1,2,3").is_err());
    assert!(Rect::parse("a,b,c,d").is_err());
}
