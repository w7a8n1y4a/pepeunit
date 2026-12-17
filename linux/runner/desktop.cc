#include "desktop.h"

#include <X11/XKBlib.h>
#include <X11/keysym.h>
#include <gdk/gdkx.h>

#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>

namespace {

constexpr const char* kWatcher = "org.kde.StatusNotifierWatcher";
constexpr const char* kItemPath = "/StatusNotifierItem";
constexpr const char* kDesktopData = "pepeunit-desktop";
constexpr const char* kItem = R"xml(
<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconPixmap" type="a(iiay)" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="ContextMenu"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="ProvideXdgActivationToken"><arg type="s" direction="in"/></method>
  </interface>
</node>
)xml";

struct TrayRegistration {
  GWeakRef window;
  guint notifier;
};

KeySym KeySymbol(const std::string& value) {
  static const std::map<std::string, KeySym> special = {
      {"SPACE", XK_space},  {"TAB", XK_Tab},       {"ESC", XK_Escape},
      {"ENTER", XK_Return}, {"DELETE", XK_Delete}, {"LEFT", XK_Left},
      {"RIGHT", XK_Right},  {"UP", XK_Up},         {"DOWN", XK_Down}};
  const auto found = special.find(value);
  return found == special.end() ? XStringToKeysym(value.c_str())
                                : found->second;
}

unsigned ModifierFor(Display* display, KeySym symbol) {
  const auto key = XKeysymToKeycode(display, symbol);
  if (key == 0) return 0;
  XModifierKeymap* modifiers = XGetModifierMapping(display);
  if (modifiers == nullptr) return 0;
  unsigned mask = 0;
  for (int modifier = 0; modifier < 8; ++modifier) {
    for (int slot = 0; slot < modifiers->max_keypermod; ++slot) {
      if (modifiers->modifiermap[modifier * modifiers->max_keypermod + slot] ==
          key) {
        mask |= 1U << modifier;
      }
    }
  }
  XFreeModifiermap(modifiers);
  return mask;
}

class Desktop {
 public:
  Desktop(FlView* view, GtkWindow* window) : window_(window) {
    g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
    channel_ = fl_method_channel_new(
        fl_engine_get_binary_messenger(fl_view_get_engine(view)),
        "pepeunit/desktop", FL_METHOD_CODEC(codec));
    fl_method_channel_set_method_call_handler(channel_, Method, this, nullptr);
    g_signal_connect(window, "delete-event", G_CALLBACK(CloseWindow), this);
    display_ = gtk_widget_get_display(GTK_WIDGET(window));
    wayland_ = !GDK_IS_X11_DISPLAY(display_) ||
               g_strcmp0(g_getenv("XDG_SESSION_TYPE"), "wayland") == 0;
    if (!wayland_) {
      xdisplay_ = gdk_x11_display_get_xdisplay(display_);
      root_ = DefaultRootWindow(xdisplay_);
      Bool detectable = False;
      XkbSetDetectableAutoRepeat(xdisplay_, True, &detectable);
      detectable_repeat_ = detectable;
      gdk_window_add_filter(nullptr, KeyEvent, this);
    }
  }

  ~Desktop() {
    if (xdisplay_ != nullptr) {
      ClearKeys();
      gdk_window_remove_filter(nullptr, KeyEvent, this);
    }
    if (watch_ != 0) g_bus_unwatch_name(watch_);
    RemoveNotifier();
    g_clear_object(&legacy_tray_);
    g_clear_object(&icon_);
    fl_method_channel_set_method_call_handler(channel_, nullptr, nullptr,
                                              nullptr);
    g_clear_object(&channel_);
  }

 private:
  static void Method(FlMethodChannel*, FlMethodCall* call, gpointer data) {
    auto* self = static_cast<Desktop*>(data);
    const std::string method = fl_method_call_get_name(call);
    if (method == "setup") {
      if (!self->ready_) {
        g_application_hold(
            G_APPLICATION(gtk_window_get_application(self->window_)));
        self->ready_ = true;
        self->SetupTray();
      }
      g_autoptr(FlValue) mode =
          fl_value_new_string(self->wayland_ ? "wayland" : "native");
      fl_method_call_respond_success(call, mode, nullptr);
    } else if (method == "bindings") {
      FlValue* values = fl_method_call_get_args(call);
      if (fl_value_get_type(values) != FL_VALUE_TYPE_MAP) {
        fl_method_call_respond_error(
            call, "bindings", "Expected a shortcut map", nullptr, nullptr);
        return;
      }
      g_autoptr(FlValue) failures = self->Bind(values);
      fl_method_call_respond_success(call, failures, nullptr);
    } else if (method == "show") {
      FlValue* token = fl_method_call_get_args(call);
      if (fl_value_get_type(token) == FL_VALUE_TYPE_STRING) {
        self->activation_token_ = fl_value_get_string(token);
      }
      self->Show();
      fl_method_call_respond_success(call, nullptr, nullptr);
    } else if (method == "getPrimarySelection") {
      if (GDK_IS_X11_DISPLAY(self->display_)) {
        GtkClipboard* selection = gtk_clipboard_get_for_display(
            self->display_, GDK_SELECTION_PRIMARY);
        gtk_clipboard_request_text(selection, PrimarySelectionText,
                                   g_object_ref(call));
      } else {
        fl_method_call_respond_success(call, nullptr, nullptr);
      }
    } else if (method == "setPrimarySelection") {
      FlValue* text = fl_method_call_get_args(call);
      if (GDK_IS_X11_DISPLAY(self->display_) &&
          fl_value_get_type(text) == FL_VALUE_TYPE_STRING) {
        GtkClipboard* selection = gtk_clipboard_get_for_display(
            self->display_, GDK_SELECTION_PRIMARY);
        gtk_clipboard_set_text(selection, fl_value_get_string(text), -1);
      }
      fl_method_call_respond_success(call, nullptr, nullptr);
    } else if (method == "quit") {
      auto* app = gtk_window_get_application(self->window_);
      fl_method_call_respond_success(call, nullptr, nullptr);
      g_application_quit(G_APPLICATION(app));
    } else {
      fl_method_call_respond_not_implemented(call, nullptr);
    }
  }

  static void PrimarySelectionText(GtkClipboard*, const gchar* text,
                                   gpointer data) {
    g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
    g_autoptr(FlValue) result =
        text == nullptr ? nullptr : fl_value_new_string(text);
    fl_method_call_respond_success(call, result, nullptr);
  }

  static gboolean CloseWindow(GtkWidget*, GdkEvent*, gpointer data) {
    auto* self = static_cast<Desktop*>(data);
    if (!self->ready_) return FALSE;
    if (self->tray_available_ || self->LegacyTrayVisible()) {
      gtk_widget_hide(GTK_WIDGET(self->window_));
    } else {
      gtk_window_iconify(self->window_);
    }
    return TRUE;
  }

  void Emit(const char* method, FlValue* value = nullptr) {
    fl_method_channel_invoke_method(channel_, method, value, nullptr, nullptr,
                                    nullptr);
  }

  void Show() {
    if (!activation_token_.empty()) {
      gtk_window_set_startup_id(window_, activation_token_.c_str());
      activation_token_.clear();
    }
    gtk_window_present_with_time(window_, timestamp_);
    timestamp_ = GDK_CURRENT_TIME;
  }

  void SetupTray() {
    if (watch_ != 0) return;
    g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
    if (executable != nullptr) {
      g_autofree gchar* directory = g_path_get_dirname(executable);
      g_autofree gchar* path = g_build_filename(
          directory, "data", "flutter_assets", "web", "favicon.png", nullptr);
      icon_ = gdk_pixbuf_new_from_file_at_scale(path, 32, 32, TRUE, nullptr);
    }
    if (icon_ != nullptr) gtk_window_set_icon(window_, icon_);
    SetupLegacyTray();
    watch_ = g_bus_watch_name(
        G_BUS_TYPE_SESSION, kWatcher, G_BUS_NAME_WATCHER_FLAGS_NONE,
        [](GDBusConnection* connection, const gchar*, const gchar*,
           gpointer data) {
          static_cast<Desktop*>(data)->RegisterNotifier(connection);
        },
        [](GDBusConnection*, const gchar*, gpointer data) {
          auto* self = static_cast<Desktop*>(data);
          self->RemoveNotifier();
          self->ToggleLegacyTray(true);
        },
        this, nullptr);
  }

  G_GNUC_BEGIN_IGNORE_DEPRECATIONS
  void SetupLegacyTray() {
    if (xdisplay_ == nullptr) return;
    legacy_tray_ =
        icon_ != nullptr
            ? gtk_status_icon_new_from_pixbuf(icon_)
            : gtk_status_icon_new_from_icon_name("applications-system");
    gtk_status_icon_set_tooltip_text(legacy_tray_, "Pepeunit");
    g_signal_connect(legacy_tray_, "activate", G_CALLBACK(ClickLegacyTray),
                     this);
  }

  static void ClickLegacyTray(GtkStatusIcon*, gpointer data) {
    auto* self = static_cast<Desktop*>(data);
    self->timestamp_ = gtk_get_current_event_time();
    self->Emit("open");
  }

  void ToggleLegacyTray(bool visible) {
    if (legacy_tray_ != nullptr)
      gtk_status_icon_set_visible(legacy_tray_, visible);
  }

  bool LegacyTrayVisible() const {
    return legacy_tray_ != nullptr && gtk_status_icon_is_embedded(legacy_tray_);
  }
  G_GNUC_END_IGNORE_DEPRECATIONS

  void RegisterNotifier(GDBusConnection* connection) {
    RemoveNotifier();
    g_autoptr(GDBusNodeInfo) node =
        g_dbus_node_info_new_for_xml(kItem, nullptr);
    static const GDBusInterfaceVTable callbacks = {
        TrayMethod, TrayProperty, nullptr, {}};
    notifier_ = g_dbus_connection_register_object(
        connection, kItemPath, node->interfaces[0], &callbacks, this, nullptr,
        nullptr);
    if (notifier_ == 0) return;
    bus_ = G_DBUS_CONNECTION(g_object_ref(connection));
    auto* registration = new TrayRegistration;
    g_weak_ref_init(&registration->window, G_OBJECT(window_));
    registration->notifier = notifier_;
    g_dbus_connection_call(connection, kWatcher, "/StatusNotifierWatcher",
                           kWatcher, "RegisterStatusNotifierItem",
                           g_variant_new("(s)", kItemPath), nullptr,
                           G_DBUS_CALL_FLAGS_NONE, 3000, nullptr,
                           NotifierRegistered, registration);
  }

  static void NotifierRegistered(GObject* source, GAsyncResult* result,
                                 gpointer data) {
    auto* registration = static_cast<TrayRegistration*>(data);
    g_autoptr(GObject) window =
        static_cast<GObject*>(g_weak_ref_get(&registration->window));
    g_weak_ref_clear(&registration->window);
    const guint notifier = registration->notifier;
    delete registration;
    g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
        G_DBUS_CONNECTION(source), result, nullptr);
    if (window == nullptr) return;
    auto* self = static_cast<Desktop*>(g_object_get_data(window, kDesktopData));
    if (self == nullptr || self->notifier_ != notifier) return;
    self->tray_available_ = reply != nullptr;
    self->ToggleLegacyTray(!self->tray_available_);
  }

  void RemoveNotifier() {
    tray_available_ = false;
    if (notifier_ == 0) return;
    g_dbus_connection_unregister_object(bus_, notifier_);
    notifier_ = 0;
    g_clear_object(&bus_);
  }

  static void TrayMethod(GDBusConnection*, const gchar*, const gchar*,
                         const gchar*, const gchar* method, GVariant* args,
                         GDBusMethodInvocation* invocation, gpointer data) {
    auto* self = static_cast<Desktop*>(data);
    if (g_str_equal(method, "ProvideXdgActivationToken")) {
      const gchar* token;
      g_variant_get(args, "(&s)", &token);
      self->activation_token_ = token;
    } else {
      self->Emit("open");
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
  }

  static GVariant* TrayProperty(GDBusConnection*, const gchar*, const gchar*,
                                const gchar*, const gchar* name, GError**,
                                gpointer data) {
    const std::string property = name;
    if (property == "Category")
      return g_variant_new_string("ApplicationStatus");
    if (property == "Id") return g_variant_new_string(APPLICATION_ID);
    if (property == "Title") return g_variant_new_string("Pepeunit");
    if (property == "Status") return g_variant_new_string("Active");
    if (property == "ItemIsMenu") return g_variant_new_boolean(FALSE);
    if (property == "Menu") return g_variant_new_object_path("/NO_DBUSMENU");
    auto* self = static_cast<Desktop*>(data);
    if (property == "IconName") {
      return g_variant_new_string(self->icon_ == nullptr ? "applications-system"
                                                         : "");
    }
    return self->IconPixmap();
  }

  GVariant* IconPixmap() const {
    GVariantBuilder pixmaps;
    g_variant_builder_init(&pixmaps, G_VARIANT_TYPE("a(iiay)"));
    if (icon_ != nullptr) {
      const int width = gdk_pixbuf_get_width(icon_);
      const int height = gdk_pixbuf_get_height(icon_);
      const int stride = gdk_pixbuf_get_rowstride(icon_);
      const int channels = gdk_pixbuf_get_n_channels(icon_);
      const auto* pixels = gdk_pixbuf_read_pixels(icon_);
      std::vector<guint8> argb;
      argb.reserve(width * height * 4);
      for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
          const auto* pixel = pixels + y * stride + x * channels;
          argb.insert(argb.end(),
                      {channels == 4 ? pixel[3] : static_cast<guint8>(255),
                       pixel[0], pixel[1], pixel[2]});
        }
      }
      auto* bytes = g_variant_new_fixed_array(G_VARIANT_TYPE_BYTE, argb.data(),
                                              argb.size(), 1);
      g_variant_builder_add(&pixmaps, "(ii@ay)", width, height, bytes);
    }
    return g_variant_builder_end(&pixmaps);
  }

  FlValue* Bind(FlValue* values) {
    ClearKeys();
    if (xdisplay_ != nullptr) {
      ignored_masks_ = {0, LockMask};
      for (const KeySym symbol : {XK_Num_Lock, XK_Scroll_Lock}) {
        const unsigned mask = ModifierFor(xdisplay_, symbol);
        if (mask == 0) continue;
        const size_t count = ignored_masks_.size();
        for (size_t i = 0; i < count; ++i)
          ignored_masks_.push_back(ignored_masks_[i] | mask);
      }
    }
    auto* failures = fl_value_new_list();
    for (size_t i = 0; i < fl_value_get_length(values); ++i) {
      FlValue* id = fl_value_get_map_key(values, i);
      FlValue* chord = fl_value_get_map_value(values, i);
      if (fl_value_get_type(id) != FL_VALUE_TYPE_STRING ||
          fl_value_get_type(chord) != FL_VALUE_TYPE_STRING)
        continue;
      if (xdisplay_ == nullptr ||
          !Grab(fl_value_get_string(id), fl_value_get_string(chord))) {
        fl_value_append(failures, id);
      }
    }
    return failures;
  }

  bool Grab(const std::string& id, const std::string& chord) {
    std::istringstream input(chord);
    std::string part;
    unsigned modifiers = 0;
    KeyCode key = 0;
    while (std::getline(input, part, '+')) {
      if (part == "Ctrl")
        modifiers |= ControlMask;
      else if (part == "Alt")
        modifiers |= Mod1Mask;
      else if (part == "Shift")
        modifiers |= ShiftMask;
      else if (part == "Meta")
        modifiers |= Mod4Mask;
      else {
        if (key != 0) return false;
        key = XKeysymToKeycode(xdisplay_, KeySymbol(part));
        if (key == 0) return false;
      }
    }
    if (key == 0 || modifiers == 0 || keys_.count({key, modifiers}) != 0)
      return false;
    gdk_x11_display_error_trap_push(display_);
    for (unsigned ignored : ignored_masks_) {
      XGrabKey(xdisplay_, key, modifiers | ignored, root_, False, GrabModeAsync,
               GrabModeAsync);
    }
    if (gdk_x11_display_error_trap_pop(display_) != 0) {
      Ungrab(key, modifiers);
      return false;
    }
    keys_.emplace(std::make_pair(key, modifiers), id);
    return true;
  }

  void Ungrab(KeyCode key, unsigned modifiers) {
    for (unsigned ignored : ignored_masks_) {
      XUngrabKey(xdisplay_, key, modifiers | ignored, root_);
    }
    XFlush(xdisplay_);
  }

  void ClearKeys() {
    for (const auto& key : keys_) Ungrab(key.first.first, key.first.second);
    keys_.clear();
    pressed_.clear();
  }

  static GdkFilterReturn KeyEvent(GdkXEvent* raw, GdkEvent*, gpointer data) {
    auto* self = static_cast<Desktop*>(data);
    auto* event = static_cast<XEvent*>(raw);
    if ((event->type != KeyPress && event->type != KeyRelease) ||
        event->xkey.window != self->root_)
      return GDK_FILTER_CONTINUE;
    const auto key = static_cast<KeyCode>(event->xkey.keycode);
    if (event->type == KeyRelease) {
      if (self->pressed_.count(key) == 0) return GDK_FILTER_CONTINUE;
      if (!self->detectable_repeat_ && XPending(self->xdisplay_) > 0) {
        XEvent next;
        XPeekEvent(self->xdisplay_, &next);
        if (next.type == KeyPress && next.xkey.time == event->xkey.time &&
            next.xkey.keycode == event->xkey.keycode)
          return GDK_FILTER_REMOVE;
      }
      self->pressed_.erase(key);
      return GDK_FILTER_REMOVE;
    }
    const unsigned modifiers =
        event->xkey.state & (ControlMask | Mod1Mask | ShiftMask | Mod4Mask);
    const auto found = self->keys_.find({key, modifiers});
    if (found == self->keys_.end()) return GDK_FILTER_CONTINUE;
    if (self->pressed_.insert(key).second) {
      if (found->second.rfind("open:", 0) == 0)
        self->timestamp_ = event->xkey.time;
      g_autoptr(FlValue) id = fl_value_new_string(found->second.c_str());
      self->Emit("shortcut", id);
    }
    return GDK_FILTER_REMOVE;
  }

  GtkWindow* window_;
  FlMethodChannel* channel_ = nullptr;
  GdkDisplay* display_ = nullptr;
  Display* xdisplay_ = nullptr;
  Window root_ = 0;
  bool wayland_ = false;
  bool detectable_repeat_ = false;
  bool ready_ = false;
  bool tray_available_ = false;
  GtkStatusIcon* legacy_tray_ = nullptr;
  GdkPixbuf* icon_ = nullptr;
  GDBusConnection* bus_ = nullptr;
  guint watch_ = 0;
  guint notifier_ = 0;
  guint32 timestamp_ = GDK_CURRENT_TIME;
  std::string activation_token_;
  std::map<std::pair<KeyCode, unsigned>, std::string> keys_;
  std::set<KeyCode> pressed_;
  std::vector<unsigned> ignored_masks_ = {0};
};

}  // namespace

void configure_desktop(FlView* view, GtkWindow* window) {
  g_object_set_data_full(
      G_OBJECT(window), kDesktopData, new Desktop(view, window),
      [](gpointer data) { delete static_cast<Desktop*>(data); });
}
