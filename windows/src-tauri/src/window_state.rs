//! Tamaño, lugar y estado maximizado de la ventana principal, guardados de forma atómica en
//! `app_data_dir/window.json`.
//!
//! Se guarda el área útil (sin los bordes invisibles de Windows) de la ventana «normal»: el lugar
//! en píxeles físicos, que es como Windows ubica las pantallas, y el tamaño en píxeles lógicos,
//! para que mida lo mismo a la vista aunque cambie la escala.
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::Duration;
use tauri::{Manager, PhysicalPosition, PhysicalSize, WebviewWindow};

const MAIN_LABEL: &str = "main";
/// Tiempo sin movimientos ni cambios de tamaño antes de escribir.
const SETTLE: Duration = Duration::from_millis(500);

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedWindow {
    pub x: i32,
    pub y: i32,
    pub width: f64,
    pub height: f64,
    /// Escala de la pantalla donde estaba al guardarla.
    pub scale: f64,
    #[serde(default)]
    pub maximized: bool,
}

impl SavedWindow {
    fn from_physical(area: Area, scale: f64, maximized: bool) -> Self {
        Self {
            x: area.x,
            y: area.y,
            width: f64::from(area.width) / scale,
            height: f64::from(area.height) / scale,
            scale,
            maximized,
        }
    }

    /// Descarta valores imposibles de un archivo tocado a mano o a medio escribir.
    fn is_valid(&self) -> bool {
        let coordinate = |value: i32| (-1_000_000..=1_000_000).contains(&value);
        let length = |value: f64| (1.0..=100_000.0).contains(&value);
        coordinate(self.x)
            && coordinate(self.y)
            && length(self.width)
            && length(self.height)
            && (0.25..=10.0).contains(&self.scale)
    }

    pub fn load(path: &Path) -> Option<Self> {
        std::fs::read(path)
            .ok()
            .and_then(|bytes| serde_json::from_slice::<Self>(&bytes).ok())
            .filter(Self::is_valid)
    }

    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let data = serde_json::to_vec_pretty(self)
            .map_err(|err| std::io::Error::new(std::io::ErrorKind::InvalidData, err))?;
        let pending = path.with_extension("json.tmp");
        std::fs::write(&pending, &data)?;
        // En Windows `rename` también reemplaza el archivo existente.
        std::fs::rename(&pending, path).inspect_err(|_| {
            let _ = std::fs::remove_file(&pending);
        })
    }
}

pub fn window_file(app_data_dir: &Path) -> PathBuf {
    app_data_dir.join("window.json")
}

/// Rectángulo en píxeles físicos del escritorio; puede tener coordenadas negativas.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Area {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
}

impl Area {
    fn overlap(&self, other: &Area) -> i64 {
        let span = |a: i32, a_len: i32, b: i32, b_len: i32| {
            let end = (i64::from(a) + i64::from(a_len)).min(i64::from(b) + i64::from(b_len));
            (end - i64::from(a.max(b))).max(0)
        };
        span(self.x, self.width, other.x, other.width)
            * span(self.y, self.height, other.y, other.height)
    }

    /// La misma área, achicada y corrida lo justo para quedar entera dentro de `bounds`.
    fn fit_inside(&self, bounds: &Area) -> Area {
        let width = self.width.min(bounds.width);
        let height = self.height.min(bounds.height);
        Area {
            x: self.x.clamp(bounds.x, bounds.x + bounds.width - width),
            y: self.y.clamp(bounds.y, bounds.y + bounds.height - height),
            width,
            height,
        }
    }

    fn centered_in(width: i32, height: i32, bounds: &Area) -> Area {
        Area {
            x: bounds.x + (bounds.width - width) / 2,
            y: bounds.y + (bounds.height - height) / 2,
            width,
            height,
        }
        .fit_inside(bounds)
    }
}

#[derive(Debug, Clone, Copy)]
struct Screen {
    /// Zona de trabajo: la pantalla sin la barra de tareas.
    work: Area,
    scale: f64,
    primary: bool,
}

#[derive(Debug, Clone, Copy, PartialEq)]
struct Placement {
    area: Area,
    scale: f64,
    maximized: bool,
}

fn to_physical(length: f64, scale: f64) -> i32 {
    (length * scale).round() as i32
}

/// Dónde abrir la ventana con las pantallas conectadas ahora. Sin datos guardados, o si su
/// pantalla ya no está, queda centrada en la principal. `None` sólo si no hay ninguna pantalla.
fn place(saved: Option<&SavedWindow>, default: (f64, f64), screens: &[Screen]) -> Option<Placement> {
    let home = saved.and_then(|saved| {
        let previous = Area {
            x: saved.x,
            y: saved.y,
            width: to_physical(saved.width, saved.scale),
            height: to_physical(saved.height, saved.scale),
        };
        screens
            .iter()
            .map(|screen| (screen, previous.overlap(&screen.work)))
            .filter(|(_, overlap)| *overlap > 0)
            .max_by_key(|(_, overlap)| *overlap)
            .map(|(screen, _)| (screen, previous))
    });
    let (width, height) = saved.map_or(default, |saved| (saved.width, saved.height));
    let (screen, area) = match home {
        Some((screen, previous)) => {
            let area = Area {
                width: to_physical(width, screen.scale),
                height: to_physical(height, screen.scale),
                ..previous
            };
            (screen, area.fit_inside(&screen.work))
        }
        None => {
            let screen = screens
                .iter()
                .find(|screen| screen.primary)
                .or_else(|| screens.first())?;
            let area = Area::centered_in(
                to_physical(width, screen.scale),
                to_physical(height, screen.scale),
                &screen.work,
            );
            (screen, area)
        }
    };
    Some(Placement {
        area,
        scale: screen.scale,
        maximized: saved.is_some_and(|saved| saved.maximized),
    })
}

/// Bordes invisibles que Windows suma alrededor del área útil, en píxeles lógicos.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
struct Insets {
    left: f64,
    top: f64,
    right: f64,
    bottom: f64,
}

impl Insets {
    fn between(outer: Area, inner: Area, scale: f64) -> Self {
        let logical = |value: i32| f64::from(value) / scale;
        Self {
            left: logical(inner.x - outer.x),
            top: logical(inner.y - outer.y),
            right: logical(outer.x + outer.width - inner.x - inner.width),
            bottom: logical(outer.y + outer.height - inner.y - inner.height),
        }
    }

    fn remove_from(&self, outer: Area, scale: f64) -> Area {
        let (left, top) = (to_physical(self.left, scale), to_physical(self.top, scale));
        Area {
            x: outer.x + left,
            y: outer.y + top,
            width: outer.width - left - to_physical(self.right, scale),
            height: outer.height - top - to_physical(self.bottom, scale),
        }
    }

    fn add_to(&self, inner: Area, scale: f64) -> Area {
        let (left, top) = (to_physical(self.left, scale), to_physical(self.top, scale));
        Area {
            x: inner.x - left,
            y: inner.y - top,
            width: inner.width + left + to_physical(self.right, scale),
            height: inner.height + top + to_physical(self.bottom, scale),
        }
    }
}

struct WindowMemory {
    path: Option<PathBuf>,
    insets: Insets,
    /// Hay una tarea esperando a que la ventana se quede quieta.
    waiting: AtomicBool,
    changes: AtomicU64,
    captures: AtomicU64,
    /// Última captura escrita y su número de orden.
    written: Mutex<(u64, Option<SavedWindow>)>,
}

/// Acomoda la ventana principal, creada oculta por `tauri.conf.json`, y la muestra. Pase lo que
/// pase con el archivo o las pantallas, termina visible.
pub fn restore(app: &tauri::AppHandle) {
    let Some(window) = app.get_webview_window(MAIN_LABEL) else {
        return;
    };
    let path = app.path().app_data_dir().ok().map(|dir| window_file(&dir));
    let saved = path.as_deref().and_then(SavedWindow::load);
    let placement = arrange(&window, saved.as_ref());
    let insets = match (outer_area(&window), inner_area(&window), window.scale_factor()) {
        (Ok(outer), Ok(inner), Ok(scale)) => Insets::between(outer, inner, scale),
        _ => Insets::default(),
    };
    app.manage(WindowMemory {
        path,
        insets,
        waiting: AtomicBool::new(false),
        changes: AtomicU64::new(0),
        captures: AtomicU64::new(0),
        written: Mutex::new((0, saved)),
    });
    let maximized = placement.filter(|placement| placement.maximized);
    if maximized.is_some() {
        let _ = window.maximize();
    }
    let _ = window.show();
    // Al mostrarla maximizada, Windows se queda con el lugar sin descontar los bordes y la ventana
    // se correría un poco en cada apertura. Se le dice adónde volver una vez a la vista.
    if let Some(Placement { area, scale, .. }) = maximized {
        set_normal_area(&window, insets.add_to(area, scale));
    }
}

fn arrange(window: &WebviewWindow, saved: Option<&SavedWindow>) -> Option<Placement> {
    let config = window
        .config()
        .app
        .windows
        .iter()
        .find(|config| config.label == MAIN_LABEL)?;
    let placement = place(saved, (config.width, config.height), &screens(window))?;
    let Placement { area, scale, .. } = placement;

    refresh_frame(window);
    // Primero el lugar: al cambiar de pantalla Windows reescala la ventana y sus bordes.
    let _ = window.set_position(PhysicalPosition::new(area.x, area.y));
    // Si ni el mínimo de la app entra en la pantalla, se afloja: es preferible a dejar los
    // controles de abajo fuera de la vista.
    let available = (f64::from(area.width) / scale, f64::from(area.height) / scale);
    let minimum = (config.min_width.unwrap_or(0.0), config.min_height.unwrap_or(0.0));
    if available.0 < minimum.0 || available.1 < minimum.1 {
        let _ = window.set_min_size(Some(tauri::LogicalSize::new(
            minimum.0.min(available.0),
            minimum.1.min(available.1),
        )));
    }
    let _ = window.set_size(PhysicalSize::new(area.width as u32, area.height as u32));
    if let (Ok(outer), Ok(inner)) = (window.outer_position(), window.inner_position()) {
        let _ = window.set_position(PhysicalPosition::new(
            area.x - (inner.x - outer.x),
            area.y - (inner.y - outer.y),
        ));
    }
    Some(placement)
}

/// Una ventana sin decoración recién creada todavía mide su área útil con la barra de título clásica
/// de Windows. Sin este recálculo `set_size` suma ese alto y la ventana crece en cada apertura.
#[cfg(windows)]
fn refresh_frame(window: &WebviewWindow) {
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        SetWindowPos, SWP_FRAMECHANGED, SWP_NOACTIVATE, SWP_NOMOVE, SWP_NOSIZE, SWP_NOZORDER,
    };
    let Ok(hwnd) = window.hwnd() else {
        return;
    };
    // No mueve ni cambia el tamaño de la ventana propia: sólo pide recalcular el marco.
    unsafe {
        SetWindowPos(
            hwnd.0 as windows_sys::Win32::Foundation::HWND,
            std::ptr::null_mut(),
            0,
            0,
            0,
            0,
            SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE,
        );
    }
}

#[cfg(not(windows))]
fn refresh_frame(_window: &WebviewWindow) {}

fn screens(window: &WebviewWindow) -> Vec<Screen> {
    let primary = window.primary_monitor().ok().flatten();
    let primary = primary.as_ref().map(|monitor| *monitor.position());
    window
        .available_monitors()
        .unwrap_or_default()
        .iter()
        .map(|monitor| {
            let work = monitor.work_area();
            Screen {
                work: area(work.position, work.size),
                scale: monitor.scale_factor(),
                primary: Some(*monitor.position()) == primary,
            }
        })
        .filter(|screen| screen.work.width > 0 && screen.work.height > 0)
        .collect()
}

fn area(position: PhysicalPosition<i32>, size: PhysicalSize<u32>) -> Area {
    Area {
        x: position.x,
        y: position.y,
        width: size.width as i32,
        height: size.height as i32,
    }
}

fn outer_area(window: &WebviewWindow) -> tauri::Result<Area> {
    Ok(area(window.outer_position()?, window.outer_size()?))
}

fn inner_area(window: &WebviewWindow) -> tauri::Result<Area> {
    Ok(area(window.inner_position()?, window.inner_size()?))
}

pub fn on_window_event(window: &tauri::Window, event: &tauri::WindowEvent) {
    if window.label() != MAIN_LABEL {
        return;
    }
    let app = window.app_handle();
    match event {
        tauri::WindowEvent::Moved(_)
        | tauri::WindowEvent::Resized(_)
        | tauri::WindowEvent::ScaleFactorChanged { .. } => remember_when_settled(app),
        tauri::WindowEvent::CloseRequested { .. } => remember(app),
        _ => {}
    }
}

/// Una sola tarea espera a que pasen `SETTLE` sin cambios; los eventos sólo corren la cuenta.
fn remember_when_settled(app: &tauri::AppHandle) {
    let Some(memory) = app.try_state::<WindowMemory>() else {
        return;
    };
    memory.changes.fetch_add(1, Ordering::SeqCst);
    if memory.waiting.swap(true, Ordering::SeqCst) {
        return;
    }
    let app = app.clone();
    tauri::async_runtime::spawn(async move {
        let memory = app.state::<WindowMemory>();
        loop {
            let seen = memory.changes.load(Ordering::SeqCst);
            tokio::time::sleep(SETTLE).await;
            if memory.changes.load(Ordering::SeqCst) != seen {
                continue;
            }
            // Se libera antes de capturar: un cambio posterior arranca su propia espera.
            memory.waiting.store(false, Ordering::SeqCst);
            remember(&app);
            return;
        }
    });
}

fn remember(app: &tauri::AppHandle) {
    let (Some(memory), Some(window)) = (
        app.try_state::<WindowMemory>(),
        app.get_webview_window(MAIN_LABEL),
    ) else {
        return;
    };
    let Some(path) = memory.path.as_deref() else {
        return;
    };
    // La captura consulta al hilo principal, así que va fuera del candado. El número de orden
    // evita que una espera vieja pise lo que se guardó al cerrar.
    let order = memory.captures.fetch_add(1, Ordering::SeqCst) + 1;
    let Some(current) = capture(&window, &memory.insets) else {
        return;
    };
    let Ok(mut written) = memory.written.lock() else {
        return;
    };
    if order < written.0 || written.1 == Some(current) {
        return;
    }
    if current.save(path).is_ok() {
        *written = (order, Some(current));
    }
}

/// Estado actual de la ventana. En pantalla completa (F11) no hay nada que guardar: vale lo último.
fn capture(window: &WebviewWindow, insets: &Insets) -> Option<SavedWindow> {
    if window.is_fullscreen().ok()? {
        return None;
    }
    let scale = window.scale_factor().ok()?;
    let saved = match hidden_normal_area(window)? {
        // Normal, incluso acomodada a un costado con Windows+flecha: vale lo que se ve.
        None => SavedWindow::from_physical(inner_area(window).ok()?, scale, false),
        Some((outer, maximized)) => {
            SavedWindow::from_physical(insets.remove_from(outer, scale), scale, maximized)
        }
    };
    saved.is_valid().then_some(saved)
}

#[cfg(windows)]
use windows_sys::Win32::{Foundation::HWND, UI::WindowsAndMessaging::WINDOWPLACEMENT};

/// Ubicación según Windows y cuánto sumarle para pasarla a coordenadas del escritorio: la da
/// respecto de la zona de trabajo, no de la pantalla.
#[cfg(windows)]
fn window_placement(window: &WebviewWindow) -> Option<(HWND, WINDOWPLACEMENT, (i32, i32))> {
    use windows_sys::Win32::UI::WindowsAndMessaging::GetWindowPlacement;
    let hwnd = window.hwnd().ok()?.0 as HWND;
    let mut placement: WINDOWPLACEMENT = unsafe { std::mem::zeroed() };
    placement.length = std::mem::size_of::<WINDOWPLACEMENT>() as u32;
    // Sólo lectura sobre una ventana propia.
    if unsafe { GetWindowPlacement(hwnd, &mut placement) } == 0 {
        return None;
    }
    let monitor = window.current_monitor().ok()??;
    let (screen, work) = (monitor.position(), monitor.work_area().position);
    Some((hwnd, placement, (work.x - screen.x, work.y - screen.y)))
}

/// Para una ventana maximizada o minimizada, el rectángulo exterior al que volvería y si vuelve
/// maximizada. `Some(None)` si está normal; `None` si Windows no responde.
#[cfg(windows)]
fn hidden_normal_area(window: &WebviewWindow) -> Option<Option<(Area, bool)>> {
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        SW_SHOWMAXIMIZED, SW_SHOWMINIMIZED, WPF_RESTORETOMAXIMIZED,
    };
    let (_, placement, (dx, dy)) = window_placement(window)?;
    let maximized = match placement.showCmd as i32 {
        SW_SHOWMAXIMIZED => true,
        SW_SHOWMINIMIZED => placement.flags & WPF_RESTORETOMAXIMIZED != 0,
        _ => return Some(None),
    };
    let normal = placement.rcNormalPosition;
    Some(Some((
        Area {
            x: normal.left + dx,
            y: normal.top + dy,
            width: normal.right - normal.left,
            height: normal.bottom - normal.top,
        },
        maximized,
    )))
}

/// Fija el rectángulo exterior al que vuelve una ventana maximizada, sin sacarla de ese estado.
#[cfg(windows)]
fn set_normal_area(window: &WebviewWindow, outer: Area) {
    use windows_sys::Win32::UI::WindowsAndMessaging::{SetWindowPlacement, SW_SHOWMAXIMIZED};
    let Some((hwnd, mut placement, (dx, dy))) = window_placement(window) else {
        return;
    };
    if placement.showCmd as i32 != SW_SHOWMAXIMIZED {
        return;
    }
    let normal = &mut placement.rcNormalPosition;
    normal.left = outer.x - dx;
    normal.top = outer.y - dy;
    normal.right = normal.left + outer.width;
    normal.bottom = normal.top + outer.height;
    unsafe { SetWindowPlacement(hwnd, &placement) };
}

#[cfg(not(windows))]
fn set_normal_area(_window: &WebviewWindow, _outer: Area) {}

#[cfg(not(windows))]
fn hidden_normal_area(window: &WebviewWindow) -> Option<Option<(Area, bool)>> {
    // Sin el rectángulo normal del sistema, sólo se guarda la ventana en estado normal.
    let special = window.is_maximized().ok()? || window.is_minimized().ok()?;
    (!special).then_some(None)
}

#[cfg(test)]
mod tests {
    use super::*;

    const DEFAULT: (f64, f64) = (1280.0, 800.0);

    fn rect(x: i32, y: i32, width: i32, height: i32) -> Area {
        Area { x, y, width, height }
    }

    fn screen(work: Area, scale: f64, primary: bool) -> Screen {
        Screen { work, scale, primary }
    }

    /// Principal de 1920×1080 con barra de tareas y otra de 2560×1440 al 125 % a la izquierda.
    fn two_screens() -> [Screen; 2] {
        [
            screen(rect(0, 0, 1920, 1032), 1.0, true),
            screen(rect(-2560, -200, 2560, 1380), 1.25, false),
        ]
    }

    fn saved(area: Area, scale: f64) -> SavedWindow {
        SavedWindow::from_physical(area, scale, false)
    }

    fn placed(saved: &SavedWindow, screens: &[Screen]) -> Placement {
        place(Some(saved), DEFAULT, screens).unwrap()
    }

    #[test]
    fn first_launch_is_centered_on_the_primary_screen() {
        let result = place(None, DEFAULT, &two_screens()).unwrap();
        assert_eq!(result.area, rect(320, 116, 1280, 800));
        assert!(!result.maximized);
    }

    #[test]
    fn first_launch_takes_what_fits_on_a_small_screen() {
        // 1366×768 al 125 %: 1280×800 lógicos serían 1600×1000.
        let work = rect(0, 0, 1366, 720);
        let result = place(None, DEFAULT, &[screen(work, 1.25, true)]).unwrap();
        assert_eq!(result.area, work);
    }

    #[test]
    fn reopens_exactly_where_it_was() {
        let area = rect(140, 60, 1516, 895);
        assert_eq!(placed(&saved(area, 1.0), &two_screens()).area, area);
    }

    #[test]
    fn keeps_negative_coordinates_of_a_second_screen() {
        let area = rect(-2400, -150, 1895, 1119);
        let result = placed(&saved(area, 1.25), &two_screens());
        assert_eq!(result.area, area);
        assert_eq!(result.scale, 1.25);
    }

    #[test]
    fn unplugged_screen_brings_the_window_to_the_primary_with_its_size() {
        let mut window = saved(rect(-2400, -150, 1500, 1000), 1.25);
        window.maximized = true;
        let result = placed(&window, &two_screens()[..1]);
        assert_eq!(result.area, rect(360, 116, 1200, 800));
        assert!(result.maximized);
    }

    #[test]
    fn scale_change_keeps_the_apparent_size_inside_the_screen() {
        let window = saved(rect(600, 100, 1200, 700), 1.0);
        let result = placed(&window, &[screen(rect(0, 0, 1920, 1032), 1.25, true)]);
        assert_eq!(result.area, rect(420, 100, 1500, 875));
    }

    #[test]
    fn window_larger_than_the_screen_shrinks_to_the_work_area() {
        let work = rect(0, 0, 1280, 672);
        let result = placed(&saved(rect(100, 100, 2400, 1300), 1.0), &[screen(work, 1.0, true)]);
        assert_eq!(result.area, work);
    }

    #[test]
    fn partly_hidden_window_comes_back_whole() {
        let result = placed(&saved(rect(1800, 1000, 1280, 800), 1.0), &two_screens());
        assert_eq!(result.area, rect(640, 232, 1280, 800));
    }

    #[test]
    fn window_between_screens_goes_to_the_one_showing_more_of_it() {
        let result = placed(&saved(rect(-300, 100, 1000, 700), 1.0), &two_screens());
        assert_eq!(result.area, rect(0, 100, 1000, 700));
    }

    #[test]
    fn maximized_window_keeps_its_normal_area() {
        let area = rect(-2000, 0, 1600, 1000);
        let window = SavedWindow::from_physical(area, 1.25, true);
        let result = placed(&window, &two_screens());
        assert_eq!((result.area, result.maximized), (area, true));
    }

    #[test]
    fn without_screens_there_is_nothing_to_place() {
        assert!(place(None, DEFAULT, &[]).is_none());
    }

    #[test]
    fn invisible_borders_are_removed_at_any_scale() {
        let insets = Insets::between(rect(92, 99, 1296, 809), rect(100, 100, 1280, 800), 1.0);
        assert_eq!(insets.remove_from(rect(92, 99, 1296, 809), 1.0), rect(100, 100, 1280, 800));
        assert_eq!(insets.remove_from(rect(0, 0, 1000, 700), 1.5), rect(12, 2, 976, 686));
        // Guardar y volver a abrir no puede correr ni agrandar la ventana.
        for scale in [1.0, 1.25, 1.5, 1.75, 2.0] {
            let outer = rect(-700, 40, 1500, 1000);
            assert_eq!(insets.add_to(insets.remove_from(outer, scale), scale), outer);
        }
    }

    #[test]
    fn missing_corrupt_or_impossible_files_are_ignored() {
        let dir = std::env::temp_dir().join(format!(
            "sideb-window-test-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let file = window_file(&dir);
        assert_eq!(SavedWindow::load(&file), None);

        let window = SavedWindow::from_physical(rect(-2400, -150, 1895, 1119), 1.25, true);
        window.save(&file).unwrap();
        // La segunda escritura reemplaza a la primera.
        window.save(&file).unwrap();
        assert_eq!(SavedWindow::load(&file), Some(window));
        assert!(!file.with_extension("json.tmp").exists());

        for broken in [
            "",
            r#"{"x": 10, "y""#,
            r#"{"x": 10, "y": 10}"#,
            r#"{"x":0,"y":0,"width":0,"height":-5,"scale":1}"#,
            r#"{"x":0,"y":0,"width":1280,"height":800,"scale":0}"#,
            r#"{"x":2147483647,"y":0,"width":1280,"height":800,"scale":1}"#,
        ] {
            std::fs::write(&file, broken).unwrap();
            assert_eq!(SavedWindow::load(&file), None, "{broken}");
        }
        let _ = std::fs::remove_dir_all(&dir);
    }
}
