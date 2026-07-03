use opencv::core::{self, CV_8UC3, Mat, Point, Scalar, Size, Vector};
use opencv::{imgcodecs, imgproc};

fn main() -> opencv::Result<()> {
    println!("Built against OpenCV {}", core::CV_VERSION);

    // Dark canvas with a filled circle and a label.
    let mut img = Mat::new_rows_cols_with_default(240, 320, CV_8UC3, Scalar::new(40., 30., 20., 0.))?;
    imgproc::circle(
        &mut img,
        Point::new(160, 110),
        60,
        Scalar::new(60., 180., 250., 0.),
        imgproc::FILLED,
        imgproc::LINE_AA,
        0,
    )?;
    imgproc::put_text_def(
        &mut img,
        "hermetic OpenCV",
        Point::new(55, 210),
        imgproc::FONT_HERSHEY_SIMPLEX,
        0.8,
        Scalar::new(255., 255., 255., 0.),
    )?;

    // Blur, then run Canny edge detection.
    let mut blurred = Mat::default();
    imgproc::gaussian_blur_def(&img, &mut blurred, Size::new(5, 5), 1.5)?;
    let mut gray = Mat::default();
    imgproc::cvt_color_def(&blurred, &mut gray, imgproc::COLOR_BGR2GRAY)?;
    let mut edges = Mat::default();
    imgproc::canny_def(&gray, &mut edges, 50., 150.)?;
    println!("Mean edge intensity: {:.2}", core::mean_def(&edges)?[0]);

    // Encode via imgcodecs (libpng comes from Bazel too, not the system).
    let mut png = Vector::<u8>::new();
    imgcodecs::imencode_def(".png", &blurred, &mut png)?;
    let out = std::env::temp_dir().join("hermetic_opencv_rs.png");
    std::fs::write(&out, png.as_slice()).expect("failed to write png");
    println!("Wrote {} ({} bytes)", out.display(), png.len());

    Ok(())
}
