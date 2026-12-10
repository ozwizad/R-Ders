// Windows release derlemesinde ek konsol penceresi açılmasın.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

// K21: Masaüstü de WebR kullanır; yerel R, sidecar, kabuk veya ağ komutu YOK.
// Rust tarafı yalnızca WebView2 penceresini ve dosya köprüsünü sağlar (docs/MASAUSTU.md §5):
//  - save_file: kullanıcıya "Kaydet" iletişim kutusu gösterir ve YALNIZCA seçilen yola yazar.
//    JS tarafına fs eklentisi/kapsamı verilmez; WebView içeriği isteğe bağlı yola yazamaz.
//  - pending_open_name / take_pending_open: komut satırı/çift tıklama ile gelen dosyayı (yalnızca
//    izinli uzantılar, boyut sınırlı) arayüze iletir. Rastgele yol okuyan komut YOK.
//  - print_page: sistem yazdırma/PDF iletişim kutusu.
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use tauri::ipc::{InvokeBody, Request, Response};
use tauri::{AppHandle, Emitter, Manager, State};
use tauri_plugin_dialog::DialogExt;

/// Arayüzün açabileceği uzantılar (src/state/actions.ts KINDS ile aynı).
const OPENABLE: &[&str] = &["rders", "csv", "tsv", "txt", "xlsx", "sav"];
/// src/data/limits.ts MAX_FILE_BYTES ile aynı (100 MB).
const MAX_OPEN_BYTES: u64 = 100 * 1024 * 1024;

#[derive(Default)]
struct Pending(Mutex<Option<PathBuf>>);

fn is_openable(p: &Path) -> bool {
    p.extension()
        .and_then(|e| e.to_str())
        .map(|e| OPENABLE.contains(&e.to_ascii_lowercase().as_str()))
        .unwrap_or(false)
}

/// Argüman listesinden açılacak ilk geçerli dosyayı bulur (argv[0] atlanır).
fn file_from_args(args: &[String]) -> Option<PathBuf> {
    args.iter()
        .skip(1)
        .map(PathBuf::from)
        .find(|p| is_openable(p) && p.is_file())
}

/// Dosya adından yol ayırıcıları ve Windows'ta yasak karakterleri temizler.
fn clean_name(name: &str) -> String {
    let base = name.rsplit(['/', '\\']).next().unwrap_or("");
    let cleaned: String = base
        .chars()
        .map(|c| if "<>:\"|?*".contains(c) || c.is_control() { '_' } else { c })
        .collect();
    let cleaned = cleaned.trim().trim_matches('.').to_string();
    if cleaned.is_empty() { "dosya".to_string() } else { cleaned }
}

/// Gövde: `[4 bayt BE ad uzunluğu][ad (UTF-8)][dosya baytları]`. Ad gövdeye gömülüdür çünkü IPC özel protokolü
/// (fetch) başarısız olup `postMessage` yedeğine düşerse başlıklar güvenilir taşınmaz ve gövde ham bayt yerine
/// JSON sayı dizisi olarak gelir (WebView2'de gözlendi); her iki biçim de kabul edilir.
/// Dönüş: yazılan yol, iptalde None. RDERS_TEST_SAVE_DIR doluysa iletişim kutusu atlanır (yalnızca CI testi).
fn split_payload(body: &InvokeBody) -> Result<(String, Vec<u8>), String> {
    let bytes: Vec<u8> = match body {
        InvokeBody::Raw(v) => v.clone(),
        InvokeBody::Json(serde_json::Value::Array(a)) => a
            .iter()
            .map(|x| x.as_u64().filter(|n| *n < 256).map(|n| n as u8).ok_or_else(|| "geçersiz bayt".to_string()))
            .collect::<Result<Vec<u8>, String>>()?,
        _ => return Err("Kaydedilecek veri bayt dizisi olarak gelmedi.".into()),
    };
    if bytes.len() < 4 {
        return Err("Kaydedilecek veri çok kısa.".into());
    }
    let n = u32::from_be_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]) as usize;
    if n == 0 || n > 1024 || bytes.len() < 4 + n {
        return Err("Geçersiz dosya adı alanı.".into());
    }
    let name = String::from_utf8_lossy(&bytes[4..4 + n]).into_owned();
    Ok((clean_name(&name), bytes[4 + n..].to_vec()))
}

#[tauri::command]
async fn save_file(app: AppHandle, request: Request<'_>) -> Result<Option<String>, String> {
    let (name, data) = split_payload(request.body())?;

    if let Some(dir) = std::env::var_os("RDERS_TEST_SAVE_DIR").filter(|d| !d.is_empty()) {
        let dir = PathBuf::from(dir);
        std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
        let target = dir.join(&name);
        std::fs::write(&target, &data).map_err(|e| e.to_string())?;
        return Ok(Some(target.to_string_lossy().into_owned()));
    }

    let ext = Path::new(&name)
        .extension()
        .and_then(|e| e.to_str())
        .map(|e| e.to_ascii_lowercase());
    let name_for_dialog = name.clone();
    let chosen = tauri::async_runtime::spawn_blocking(move || {
        let mut d = app.dialog().file().set_file_name(name_for_dialog);
        if let Some(e) = ext.as_deref() {
            d = d.add_filter(e.to_uppercase(), &[e]);
        }
        d.blocking_save_file()
    })
    .await
    .map_err(|e| e.to_string())?;

    let Some(fp) = chosen else { return Ok(None) };
    let path = fp.into_path().map_err(|e| e.to_string())?;
    std::fs::write(&path, &data).map_err(|e| format!("Dosya yazılamadı: {e}"))?;
    Ok(Some(path.to_string_lossy().into_owned()))
}

/// Bekleyen (komut satırından gelen) dosyanın adı; yoksa None. Dosyayı tüketmez.
#[tauri::command]
fn pending_open_name(state: State<'_, Pending>) -> Option<String> {
    state
        .0
        .lock()
        .ok()?
        .as_ref()
        .and_then(|p| p.file_name())
        .map(|n| n.to_string_lossy().into_owned())
}

/// Bekleyen dosyanın baytları (bir kez verilir).
#[tauri::command]
fn take_pending_open(state: State<'_, Pending>) -> Result<Response, String> {
    let path = state
        .0
        .lock()
        .map_err(|_| "kilit hatası".to_string())?
        .take()
        .ok_or_else(|| "Açılacak dosya yok.".to_string())?;
    let len = std::fs::metadata(&path).map_err(|e| e.to_string())?.len();
    if len > MAX_OPEN_BYTES {
        return Err("Dosya çok büyük (en çok 100 MB).".into());
    }
    let bytes = std::fs::read(&path).map_err(|e| format!("Dosya okunamadı: {e}"))?;
    Ok(Response::new(bytes))
}

#[tauri::command]
fn print_page(window: tauri::WebviewWindow) -> Result<(), String> {
    window.print().map_err(|e| e.to_string())
}

/// Ana pencere yapılandırmadan (tauri.conf.json, "create": false) elle oluşturulur: wry, WebView2'ye her zaman
/// kendi `AdditionalBrowserArguments` değerini verir ve bu, `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` ortam
/// değişkenini geçersiz kılar; böylece tauri-driver/msedgedriver'ın istediği `--remote-debugging-port`
/// (WebDriver ile uçtan uca test) hiç uygulanmaz ve "DevToolsActivePort file doesn't exist" hatası alınır.
/// Güvenlik: ortam değişkeninden YALNIZCA `--remote-debugging-port=<sayı>` belirteci alınır.
fn create_main_window(app: &tauri::App) -> tauri::Result<()> {
    let cfg = app
        .config()
        .app
        .windows
        .iter()
        .find(|w| w.label == "main")
        .cloned()
        .ok_or_else(|| tauri::Error::WindowNotFound)?;
    #[allow(unused_mut)]
    let mut builder = tauri::WebviewWindowBuilder::from_config(app.handle(), &cfg)?;
    #[cfg(windows)]
    {
        if let Ok(extra) = std::env::var("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS") {
            let allowed: Vec<&str> = extra
                .split_whitespace()
                .filter(|t| {
                    t.strip_prefix("--remote-debugging-port=")
                        .map(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()))
                        .unwrap_or(false)
                })
                .collect();
            if !allowed.is_empty() {
                // wry'nin varsayılanı + izinli belirteçler
                let all = format!("--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection {}", allowed.join(" "));
                builder = builder.additional_browser_args(&all);
            }
        }
    }
    builder.build()?;
    Ok(())
}

fn main() {
    tauri::Builder::default()
        // Tek örnek: ikinci başlatmada (ör. .rders çift tıklama) dosya çalışan pencereye iletilir.
        .plugin(tauri_plugin_single_instance::init(|app, args, _cwd| {
            if let Some(p) = file_from_args(&args) {
                if let Ok(mut g) = app.state::<Pending>().0.lock() {
                    *g = Some(p);
                }
                let _ = app.emit("rders://open", ());
            }
            if let Some(w) = app.get_webview_window("main") {
                let _ = w.unminimize();
                let _ = w.set_focus();
            }
        }))
        .plugin(tauri_plugin_dialog::init())
        .manage(Pending::default())
        .setup(|app| {
            let args: Vec<String> = std::env::args().collect();
            if let Some(p) = file_from_args(&args) {
                if let Ok(mut g) = app.state::<Pending>().0.lock() {
                    *g = Some(p);
                }
            }
            create_main_window(app)?;
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![save_file, pending_open_name, take_pending_open, print_page])
        .run(tauri::generate_context!())
        .expect("R-Ders başlatılırken hata oluştu");
}
