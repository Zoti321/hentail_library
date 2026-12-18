#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]
use hentai_core::resource::{LocalTailPages, PageReadLimits};
use std::sync::atomic::AtomicBool;
#[test]
fn tail_reads_natural_order_backwards_without_touching_reader_session() {
    let dir = tempfile::tempdir().unwrap().keep();
    for name in ["1.png", "2.png", "10.png"] {
        image::RgbImage::new(4, 6)
            .save(dir.as_path().join(name))
            .unwrap();
    }
    let path = dir.as_path().to_str().unwrap();
    hentai_core::reader::open_reader("active", path, "dir").unwrap();
    let before = hentai_core::reader::session_path_and_type("active").unwrap();
    let cancel = AtomicBool::new(false);
    let mut pages =
        LocalTailPages::open(path, "dir", 2, PageReadLimits::default(), &cancel).unwrap();
    assert_eq!(pages.page_ordinals(), vec![2, 1]);
    let last = pages.read_next(&cancel).unwrap().unwrap();
    assert!(last.page.location.ends_with("10.png"));
    assert_eq!((last.width, last.height), (4, 6));
    assert_eq!(pages.read_next(&cancel).unwrap().unwrap().page.ordinal, 1);
    assert!(pages.read_next(&cancel).unwrap().is_none());
    assert_eq!(
        hentai_core::reader::session_path_and_type("active").unwrap(),
        before
    );
    hentai_core::reader::close_reader("active");
}

#[test]
fn cbz_tail_is_bounded_and_source_changes_are_detected() {
    use std::io::Write;
    let dir = tempfile::tempdir().unwrap().keep();
    let path = dir.join("comic.cbz");
    let mut writer = zip::ZipWriter::new(std::fs::File::create(&path).unwrap());
    for name in ["10.png", "2.png", "1.png"] {
        writer
            .start_file(name, zip::write::SimpleFileOptions::default())
            .unwrap();
        let mut png = std::io::Cursor::new(Vec::new());
        image::DynamicImage::new_rgb8(4, 6)
            .write_to(&mut png, image::ImageFormat::Png)
            .unwrap();
        writer.write_all(&png.into_inner()).unwrap();
    }
    writer.finish().unwrap();
    let original = std::fs::read(&path).unwrap();
    let cancel = AtomicBool::new(false);
    let mut pages = LocalTailPages::open(
        path.to_str().unwrap(),
        "cbz",
        20,
        PageReadLimits::default(),
        &cancel,
    )
    .unwrap();
    assert_eq!(pages.page_ordinals(), vec![2, 1, 0]);
    let image = pages.read_next(&cancel).unwrap().unwrap();
    assert_eq!(image.page.location, "10.png");
    assert_eq!(std::fs::read(&path).unwrap(), original);
    std::fs::write(&path, b"replacement").unwrap();
    assert!(pages.read_next(&cancel).is_err());
}

#[test]
fn rejects_remote_zero_empty_damaged_cancelled_and_oversized_pages() {
    use std::sync::atomic::Ordering;
    let cancel = AtomicBool::new(false);
    assert!(LocalTailPages::open(
        "https://example.invalid/book.cbz",
        "cbz",
        10,
        PageReadLimits::default(),
        &cancel
    )
    .is_err());
    let dir = tempfile::tempdir().unwrap().keep();
    let path = dir.to_str().unwrap();
    assert!(LocalTailPages::open(path, "dir", 0, PageReadLimits::default(), &cancel).is_err());
    assert!(LocalTailPages::open(path, "dir", 10, PageReadLimits::default(), &cancel).is_err());
    std::fs::write(dir.join("page.png"), b"broken png").unwrap();
    let mut pages =
        LocalTailPages::open(path, "dir", 10, PageReadLimits::default(), &cancel).unwrap();
    assert!(pages.read_next(&cancel).is_err());
    image::RgbImage::new(4, 6)
        .save(dir.join("page.png"))
        .unwrap();
    let mut pages = LocalTailPages::open(
        path,
        "dir",
        10,
        PageReadLimits {
            max_encoded_bytes: 1,
            ..PageReadLimits::default()
        },
        &cancel,
    )
    .unwrap();
    assert!(pages.read_next(&cancel).is_err());
    let mut pages = LocalTailPages::open(
        path,
        "dir",
        10,
        PageReadLimits {
            max_pixels: 1,
            ..PageReadLimits::default()
        },
        &cancel,
    )
    .unwrap();
    assert!(pages.read_next(&cancel).is_err());
    cancel.store(true, Ordering::Release);
    assert!(LocalTailPages::open(path, "dir", 10, PageReadLimits::default(), &cancel).is_err());
}

#[test]
fn ocr_geometry_and_request_identity_round_trip_without_fabricated_fields() {
    use hentai_core::publication_date_recognition::*;
    use hentai_core::resource::ResourcePage;
    let identity = OcrRequestIdentity {
        task_id: "task".into(),
        attempt_id: "attempt-1".into(),
        comic_id: "comic".into(),
        source_revision: "revision".into(),
        page: ResourcePage {
            ordinal: 3,
            location: "copyright.png".into(),
        },
        image_sha256: "image-digest".into(),
    };
    let transform = OcrImageTransform {
        a: 0.0,
        b: 1.0,
        c: -1.0,
        d: 0.0,
        tx: 100.0,
        ty: 20.0,
    };
    assert_eq!(transform.map_point(10.0, 30.0), (70.0, 30.0));
    let result = OcrPageResult::Recognized(
        OcrObservation {
            quality_warnings: Vec::new(),
            identity: identity.clone(),
            provenance: OcrProvenance {
                backend: "fixture".into(),
                backend_version: "1".into(),
                model: None,
                model_version: None,
                model_sha256: None,
            },
            raw_text: None,
            blocks: vec![OcrTextBlock {
                raw_text: "初版 2024年6月15日".into(),
                region: Some(OcrRegion {
                    left: 10.0,
                    top: 30.0,
                    right: 20.0,
                    bottom: 40.0,
                }),
                confidence: None,
            }],
            input_width: 80,
            input_height: 60,
            input_to_page: transform,
        }
        .into(),
    );
    let decoded: OcrPageResult =
        serde_json::from_str(&serde_json::to_string(&result).unwrap()).unwrap();
    assert_eq!(decoded, result);
    if let OcrPageResult::Recognized(mut observation) = result {
        assert!(observation.validate().is_ok());
        observation.blocks[0].confidence = Some(f64::NAN);
        assert!(observation.validate().is_err());
        observation.blocks[0].confidence = Some(99.0);
        assert!(observation.validate().is_ok());
        observation.blocks[0].region.as_mut().unwrap().right = 81.0;
        assert!(observation.validate().is_err());
        observation.blocks[0].region = None;
        observation.input_width = 0;
        assert!(observation.validate().is_err());
    }
    assert!(decoded.matches_request(&identity));
    let mut newer = identity;
    newer.attempt_id = "attempt-2".into();
    assert!(!decoded.matches_request(&newer));
}

#[test]
fn valid_rar4_rar5_and_cbr_tail_pages_decode_without_source_or_reader_changes() {
    use sha2::{Digest, Sha256};
    let root = tempfile::tempdir().unwrap().keep();
    image::RgbImage::new(2, 2)
        .save(root.join("active.png"))
        .unwrap();
    let active = "rar-tail-independent-reader";
    hentai_core::reader::open_reader(active, root.to_str().unwrap(), "dir").unwrap();
    let reader_before = hentai_core::reader::session_path_and_type(active).unwrap();
    let cancel = AtomicBool::new(false);
    for version in [4, 5] {
        let fixture = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("../../tests/fixtures/comics")
            .join(format!("image-rar{version}.rar"));
        let original = std::fs::read(&fixture).unwrap();
        for extension in ["rar", "cbr"] {
            let path = root.join(format!("image-rar{version}.{extension}"));
            std::fs::copy(&fixture, &path).unwrap();
            let mut pages = LocalTailPages::open(
                path.to_str().unwrap(),
                extension,
                2,
                PageReadLimits::default(),
                &cancel,
            )
            .unwrap();
            // Members are physically 10, 2, 1: the neutral reader must sort
            // naturally, then inspect exactly the last two Pages in reverse.
            assert_eq!(pages.page_ordinals(), vec![2, 1]);
            for (ordinal, name, dimensions, rgb, digest) in [
                (
                    2,
                    "10.png",
                    (8, 10),
                    [0, 0, 255],
                    "ba94ef86701b82db6c78d10895a42b4761e11168081ca60a5c1dfd7ac3f4c8e0",
                ),
                (
                    1,
                    "2.png",
                    (6, 8),
                    [0, 255, 0],
                    "49a812470402ab78c092fc4f35066c9eb0f4ee3c73a73475c24a69ed159e7517",
                ),
            ] {
                let page = pages.read_next(&cancel).unwrap().unwrap();
                assert_eq!(page.page.ordinal, ordinal);
                assert_eq!(page.page.location, name);
                assert_eq!((page.width, page.height), dimensions);
                assert_eq!(page.image_sha256, digest);
                assert_eq!(format!("{:x}", Sha256::digest(&page.encoded_bytes)), digest);
                let decoded = image::load_from_memory(&page.encoded_bytes)
                    .unwrap()
                    .to_rgb8();
                assert_eq!(decoded.dimensions(), dimensions);
                assert!(decoded.pixels().all(|pixel| pixel.0 == rgb));
            }
            assert!(pages.read_next(&cancel).unwrap().is_none());
            pages.revalidate(&cancel).unwrap();
            assert_eq!(std::fs::read(&path).unwrap(), original);
            assert_eq!(
                hentai_core::reader::session_path_and_type(active).unwrap(),
                reader_before
            );
        }
    }
    hentai_core::reader::close_reader(active);
}

#[test]
fn neutral_format_paths_cover_sevenz_epub_pdf_and_damaged_rar_images() {
    use std::io::Write;
    let root = tempfile::tempdir().unwrap().keep();
    let images = root.join("pages");
    std::fs::create_dir(&images).unwrap();
    image::RgbImage::new(4, 6)
        .save(images.join("1.png"))
        .unwrap();
    let cb7 = root.join("comic.cb7");
    sevenz_rust::compress_to_path(&images, &cb7).unwrap();
    let cancel = AtomicBool::new(false);
    let mut sevenz = LocalTailPages::open(
        cb7.to_str().unwrap(),
        "cb7",
        10,
        PageReadLimits::default(),
        &cancel,
    )
    .unwrap();
    assert_eq!(sevenz.page_ordinals(), vec![0]);
    assert_eq!(sevenz.read_next(&cancel).unwrap().unwrap().width, 4);
    let epub = root.join("comic.epub");
    let mut writer = zip::ZipWriter::new(std::fs::File::create(&epub).unwrap());
    writer
        .start_file("1.png", zip::write::SimpleFileOptions::default())
        .unwrap();
    writer
        .write_all(&std::fs::read(images.join("1.png")).unwrap())
        .unwrap();
    writer.finish().unwrap();
    let mut pages = LocalTailPages::open(
        epub.to_str().unwrap(),
        "epub",
        1,
        PageReadLimits::default(),
        &cancel,
    )
    .unwrap();
    assert_eq!(pages.read_next(&cancel).unwrap().unwrap().height, 6);
    for name in ["sample-rar4.rar", "sample-rar5.rar"] {
        let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("../../tests/fixtures/comics")
            .join(name);
        let mut pages = LocalTailPages::open(
            path.to_str().unwrap(),
            "rar",
            1,
            PageReadLimits::default(),
            &cancel,
        )
        .unwrap();
        // Existing RAR fixtures contain placeholder bytes, not actual encoded images.
        assert!(pages.read_next(&cancel).is_err());
    }
    use lopdf::{dictionary, Document, Object};
    let mut document = Document::with_version("1.5");
    let pages_id = document.new_object_id();
    let page_id = document.add_object(dictionary! {"Type"=>"Page","Parent"=>pages_id,"MediaBox"=>vec![0.into(),0.into(),400.into(),600.into()]});
    document.objects.insert(
        pages_id,
        Object::Dictionary(dictionary! {"Type"=>"Pages","Kids"=>vec![page_id.into()],"Count"=>1}),
    );
    let catalog_id = document.add_object(dictionary! {"Type"=>"Catalog","Pages"=>pages_id});
    document.trailer.set("Root", catalog_id);
    let pdf = root.join("comic.pdf");
    document.save(&pdf).unwrap();
    let mut pages = LocalTailPages::open(
        pdf.to_str().unwrap(),
        "pdf",
        10,
        PageReadLimits::default(),
        &cancel,
    )
    .unwrap();
    assert_eq!(pages.page_ordinals(), vec![0]);
    assert_eq!(pages.read_next(&cancel).unwrap().unwrap().width, 1600);
}
