// Windows release derlemesinde ek konsol penceresi açılmasın.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

// K21: Masaüstü de WebR kullanır; yerel R, sidecar, kabuk, dosya sistemi veya ağ komutu YOK.
// Rust tarafı yalnızca WebView2 penceresini açar; hiçbir özel komut (invoke) tanımlı değildir.
fn main() {
    tauri::Builder::default()
        .run(tauri::generate_context!())
        .expect("R-Ders başlatılırken hata oluştu");
}
