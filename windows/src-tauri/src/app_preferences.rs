//! Installation-wide Windows preferences persisted atomically in `app_data_dir/preferences.json`.
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct AppPreferences {
    #[serde(default = "default_true")]
    pub normalize_volume: bool,
    #[serde(default = "default_true")]
    pub autoplay: bool,
    #[serde(default)]
    pub sticky_shuffle: bool,
    #[serde(default)]
    pub prevent_duplicates: bool,
    #[serde(default = "default_true")]
    pub enable_history: bool,
    #[serde(default)]
    pub play_on_start: bool,
}

impl Default for AppPreferences {
    fn default() -> Self {
        Self {
            normalize_volume: true,
            autoplay: true,
            sticky_shuffle: false,
            prevent_duplicates: false,
            enable_history: true,
            play_on_start: false,
        }
    }
}

#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AppPreferencesPatch {
    pub normalize_volume: Option<bool>,
    pub autoplay: Option<bool>,
    pub sticky_shuffle: Option<bool>,
    pub prevent_duplicates: Option<bool>,
    pub enable_history: Option<bool>,
    pub play_on_start: Option<bool>,
}

impl AppPreferences {
    pub fn apply(&mut self, patch: AppPreferencesPatch) {
        if let Some(v) = patch.normalize_volume {
            self.normalize_volume = v;
        }
        if let Some(v) = patch.autoplay {
            self.autoplay = v;
        }
        if let Some(v) = patch.sticky_shuffle {
            self.sticky_shuffle = v;
        }
        if let Some(v) = patch.prevent_duplicates {
            self.prevent_duplicates = v;
        }
        if let Some(v) = patch.enable_history {
            self.enable_history = v;
        }
        if let Some(v) = patch.play_on_start {
            self.play_on_start = v;
        }
    }

    pub fn load(path: &Path) -> Self {
        std::fs::read(path)
            .ok()
            .and_then(|bytes| serde_json::from_slice::<Self>(&bytes).ok())
            .unwrap_or_default()
    }

    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let data = serde_json::to_vec_pretty(self)
            .map_err(|err| std::io::Error::new(std::io::ErrorKind::InvalidData, err))?;
        let pending = path.with_extension("json.tmp");
        std::fs::write(&pending, &data)?;
        #[cfg(windows)]
        {
            use std::os::windows::ffi::OsStrExt;
            let from: Vec<u16> = pending.as_os_str().encode_wide().chain(Some(0)).collect();
            let to: Vec<u16> = path.as_os_str().encode_wide().chain(Some(0)).collect();
            let ok = unsafe {
                windows_sys::Win32::Storage::FileSystem::MoveFileExW(
                    from.as_ptr(),
                    to.as_ptr(),
                    windows_sys::Win32::Storage::FileSystem::MOVEFILE_REPLACE_EXISTING
                        | windows_sys::Win32::Storage::FileSystem::MOVEFILE_WRITE_THROUGH,
                )
            };
            if ok == 0 {
                let _ = std::fs::remove_file(&pending);
                return Err(std::io::Error::last_os_error());
            }
        }
        #[cfg(not(windows))]
        std::fs::rename(&pending, path)?;
        Ok(())
    }
}

pub fn preferences_file(app_data_dir: &Path) -> PathBuf {
    app_data_dir.join("preferences.json")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn defaults_preserve_legacy_behavior() {
        let prefs = AppPreferences::default();
        assert!(prefs.normalize_volume);
        assert!(prefs.autoplay);
        assert!(!prefs.sticky_shuffle);
        assert!(!prefs.prevent_duplicates);
        assert!(prefs.enable_history);
        assert!(!prefs.play_on_start);
    }

    #[test]
    fn partial_json_fills_missing_fields_with_defaults() {
        let parsed: AppPreferences = serde_json::from_str(r#"{"autoplay": false}"#).unwrap();
        assert!(parsed.normalize_volume);
        assert!(!parsed.autoplay);
        assert!(!parsed.sticky_shuffle);
        assert!(parsed.enable_history);
    }

    #[test]
    fn roundtrip_save_and_load_with_patch() {
        let dir = std::env::temp_dir().join(format!(
            "sideb-prefs-test-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let file = preferences_file(&dir);
        let mut prefs = AppPreferences::default();
        prefs.apply(AppPreferencesPatch {
            normalize_volume: Some(false),
            sticky_shuffle: Some(true),
            prevent_duplicates: Some(true),
            play_on_start: Some(true),
            ..Default::default()
        });
        prefs.save(&file).unwrap();
        let loaded = AppPreferences::load(&file);
        assert_eq!(loaded, prefs);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
