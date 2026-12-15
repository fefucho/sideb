use crate::app_preferences::{AppPreferences, AppPreferencesPatch};
use crate::visual_provider::host::Host;
use crate::{AppState, CommandError};
use serde::Serialize;
use std::path::Path;
use std::sync::Arc;
use tauri::Manager;

#[tauri::command]
pub(crate) fn open_external_url(url: String) -> Result<(), CommandError> {
    let parsed = reqwest::Url::parse(&url).map_err(|_| CommandError::new("INVALID_URL", "Enlace no válido."))?;
    if !matches!(parsed.scheme(), "https" | "http") || parsed.host_str().is_none() || !parsed.username().is_empty() || parsed.password().is_some() {
        return Err(CommandError::new("INVALID_URL", "Enlace no válido."));
    }
    #[cfg(windows)] {
        use std::os::windows::ffi::OsStrExt;
        let operation:Vec<u16> = std::ffi::OsStr::new("open").encode_wide().chain(Some(0)).collect();
        let target:Vec<u16> = std::ffi::OsStr::new(parsed.as_str()).encode_wide().chain(Some(0)).collect();
        let result = unsafe { windows_sys::Win32::UI::Shell::ShellExecuteW(std::ptr::null_mut(), operation.as_ptr(), target.as_ptr(), std::ptr::null(), std::ptr::null(), 1) };
        if result as isize <= 32 { return Err(CommandError::new("OPEN_URL_FAILED", "No se pudo abrir el enlace.")); }
    }
    #[cfg(not(windows))] return Err(CommandError::new("UNSUPPORTED_PLATFORM", "Esta acción requiere Windows."));
    #[cfg(windows)] Ok(())
}

#[tauri::command]
pub(crate) fn open_data_folder(app: tauri::AppHandle) -> Result<(), CommandError> {
    let dir = app
        .path()
        .app_data_dir()
        .map_err(|_| CommandError::new("DATA_DIR_UNAVAILABLE", "No se pudo ubicar la carpeta de datos."))?;
    let _ = std::fs::create_dir_all(&dir);
    #[cfg(windows)] {
        use std::os::windows::ffi::OsStrExt;
        let operation: Vec<u16> = std::ffi::OsStr::new("open").encode_wide().chain(Some(0)).collect();
        let target: Vec<u16> = dir.as_os_str().encode_wide().chain(Some(0)).collect();
        let result = unsafe {
            windows_sys::Win32::UI::Shell::ShellExecuteW(
                std::ptr::null_mut(),
                operation.as_ptr(),
                target.as_ptr(),
                std::ptr::null(),
                std::ptr::null(),
                1,
            )
        };
        if result as isize <= 32 {
            return Err(CommandError::new("OPEN_FOLDER_FAILED", "No se pudo abrir la carpeta de datos."));
        }
    }
    #[cfg(not(windows))]
    return Err(CommandError::new("UNSUPPORTED_PLATFORM", "Esta acción requiere Windows."));
    #[cfg(windows)]
    Ok(())
}

#[tauri::command]
pub(crate) fn get_app_preferences(state: tauri::State<'_, AppState>) -> Result<AppPreferences, CommandError> {
    state
        .preferences
        .read()
        .map(|prefs| prefs.clone())
        .map_err(|_| CommandError::new("LOCK_ERROR", "No se pudieron leer las preferencias."))
}

#[tauri::command]
pub(crate) fn update_app_preferences(
    state: tauri::State<'_, AppState>,
    patch: AppPreferencesPatch,
) -> Result<AppPreferences, CommandError> {
    let (next, normalize_changed) = {
        let mut prefs = state
            .preferences
            .write()
            .map_err(|_| CommandError::new("LOCK_ERROR", "No se pudieron guardar las preferencias."))?;
        let previous_normalize = prefs.normalize_volume;
        prefs.apply(patch);
        let cloned = prefs.clone();
        (cloned, previous_normalize != prefs.normalize_volume)
    };

    if let Ok(path_guard) = state.preferences_path.read() {
        if let Some(path) = path_guard.as_ref() {
            let _ = next.save(path);
        }
    }

    if let Ok(mut pb) = state.playback.lock() {
        pb.runtime.apply_preferences(&next);
        if normalize_changed {
            if let Ok(Some(player)) = state.player.read().map(|p| p.clone()) {
                let gain = crate::volume::combined_gain(
                    pb.volume,
                    pb.runtime.exponential_volume,
                    pb.runtime.effective_track_gain(),
                );
                let _ = player.set_gain(gain);
            }
        }
    }

    Ok(next)
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct StorageUsageDto {
    pub audio_cache_bytes: u64,
    pub animated_artwork_bytes: u64,
    pub visual_provider_bytes: u64,
    pub database_bytes: u64,
    pub playback_state_bytes: u64,
    pub total_bytes: u64,
}

fn dir_size(path: &Path) -> u64 {
    let Ok(entries) = std::fs::read_dir(path) else {
        return 0;
    };
    let mut total = 0u64;
    for entry in entries.flatten() {
        let entry_path = entry.path();
        if let Ok(meta) = entry.metadata() {
            if meta.is_dir() {
                total = total.saturating_add(dir_size(&entry_path));
            } else {
                total = total.saturating_add(meta.len());
            }
        }
    }
    total
}

fn database_size(app_data_dir: &Path) -> u64 {
    ["sideb.db", "sideb.db-wal", "sideb.db-shm"]
        .iter()
        .map(|name| std::fs::metadata(app_data_dir.join(name)).map(|m| m.len()).unwrap_or(0))
        .fold(0u64, u64::saturating_add)
}

fn clear_dir_best_effort(path: &Path) -> u64 {
    if let Ok(entries) = std::fs::read_dir(path) {
        for entry in entries.flatten() {
            let entry_path = entry.path();
            if entry_path.is_dir() {
                let _ = std::fs::remove_dir_all(&entry_path);
            } else {
                let _ = std::fs::remove_file(&entry_path);
            }
        }
    }
    dir_size(path)
}

#[tauri::command]
pub(crate) async fn get_storage_usage(
    app: tauri::AppHandle,
    host: tauri::State<'_, Arc<Host>>,
) -> Result<StorageUsageDto, CommandError> {
    let cache_dir = app.path().app_cache_dir().ok();
    let data_dir = app.path().app_data_dir().ok();
    let visual_provider_bytes = host.cache_size().await;

    let (audio_cache_bytes, animated_artwork_bytes, database_bytes, playback_state_bytes) =
        tauri::async_runtime::spawn_blocking(move || {
            let audio = cache_dir
                .as_ref()
                .map(|dir| dir_size(&dir.join("audio_cache")))
                .unwrap_or(0);
            let artwork = cache_dir
                .as_ref()
                .map(|dir| dir_size(&dir.join("AnimatedArtwork")))
                .unwrap_or(0);
            let db = data_dir.as_deref().map(database_size).unwrap_or(0);
            let playback = data_dir
                .as_ref()
                .map(|dir| dir_size(&dir.join("Playback")))
                .unwrap_or(0);
            (audio, artwork, db, playback)
        })
        .await
        .map_err(|_| CommandError::new("STORAGE_READ_FAILED", "No se pudo calcular el espacio ocupado."))?;

    let total_bytes = audio_cache_bytes
        .saturating_add(animated_artwork_bytes)
        .saturating_add(visual_provider_bytes)
        .saturating_add(database_bytes)
        .saturating_add(playback_state_bytes);

    Ok(StorageUsageDto {
        audio_cache_bytes,
        animated_artwork_bytes,
        visual_provider_bytes,
        database_bytes,
        playback_state_bytes,
        total_bytes,
    })
}

#[tauri::command]
pub(crate) async fn clear_audio_cache(app: tauri::AppHandle) -> Result<u64, CommandError> {
    let audio_cache = app
        .path()
        .app_cache_dir()
        .map_err(|_| CommandError::new("CACHE_UNAVAILABLE", "La caché de audio no está disponible."))?
        .join("audio_cache");
    tauri::async_runtime::spawn_blocking(move || clear_dir_best_effort(&audio_cache))
        .await
        .map_err(|_| CommandError::new("CACHE_CLEAR_FAILED", "No se pudo limpiar la caché de audio."))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dir_size_and_clear_handle_nested_files() {
        let dir = std::env::temp_dir().join(format!(
            "sideb-storage-test-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let nested = dir.join("sub");
        std::fs::create_dir_all(&nested).unwrap();
        std::fs::write(dir.join("a.bin"), vec![1u8; 1024]).unwrap();
        std::fs::write(nested.join("b.bin"), vec![2u8; 2048]).unwrap();
        assert_eq!(dir_size(&dir), 3072);
        let remaining = clear_dir_best_effort(&dir);
        assert_eq!(remaining, 0);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
