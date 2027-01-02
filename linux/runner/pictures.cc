#include "pictures.h"

#include <gtk/gtk.h>

#include <cstring>

namespace {

struct Pictures {
  FlMethodChannel* channel;

  // The path of a file that was dropped and that nobody has asked for yet, or
  // null.
  gchar* waiting;
};

void pictures_free(gpointer data) {
  Pictures* self = static_cast<Pictures*>(data);
  g_object_unref(self->channel);
  g_free(self->waiting);
  g_free(self);
}

// The path of the first of some addresses that is a file, or null.
gchar* first_file(gchar** uris) {
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; uri++) {
    gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path != nullptr) return path;
  }
  return nullptr;
}

FlValue* file_value(const gchar* path) {
  if (path == nullptr) return fl_value_new_null();
  FlValue* file = fl_value_new_map();
  fl_value_set_string_take(file, "path", fl_value_new_string(path));
  return file;
}

void respond(FlMethodCall* call, FlValue* value) {
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond_success(call, value, &error)) {
    g_warning("Failed to answer about a picture: %s", error->message);
  }
}

GtkClipboard* clipboard() {
  return gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
}

// A file that was copied in a file manager.
void paste_file_cb(GtkClipboard*, gchar** uris, gpointer data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
  g_autofree gchar* path = first_file(uris);
  g_autoptr(FlValue) file = file_value(path);
  respond(call, file);
}

void paste_cb(GtkClipboard* from, GdkPixbuf* picture, gpointer data) {
  if (picture == nullptr) {
    gtk_clipboard_request_uris(from, paste_file_cb, data);
    return;
  }
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
  g_autofree gchar* png = nullptr;
  gsize size = 0;
  g_autoptr(FlValue) file = nullptr;
  if (gdk_pixbuf_save_to_buffer(picture, &png, &size, "png", nullptr,
                                nullptr)) {
    file = fl_value_new_map();
    fl_value_set_string_take(
        file, "bytes",
        fl_value_new_uint8_list(reinterpret_cast<const uint8_t*>(png), size));
  }
  respond(call, file);
}

gboolean copy(FlValue* arguments) {
  FlValue* png = fl_value_lookup_string(arguments, "png");
  if (png == nullptr) return FALSE;
  g_autoptr(GInputStream) stream = g_memory_input_stream_new_from_data(
      fl_value_get_uint8_list(png), fl_value_get_length(png), nullptr);
  g_autoptr(GdkPixbuf) picture =
      gdk_pixbuf_new_from_stream(stream, nullptr, nullptr);
  if (picture == nullptr) return FALSE;
  gtk_clipboard_set_image(clipboard(), picture);
  return TRUE;
}

void method_call_cb(FlMethodChannel*, FlMethodCall* call, gpointer data) {
  Pictures* self = static_cast<Pictures*>(data);
  const gchar* method = fl_method_call_get_name(call);
  if (strcmp(method, "paste") == 0) {
    gtk_clipboard_request_image(clipboard(), paste_cb, g_object_ref(call));
  } else if (strcmp(method, "copy") == 0) {
    g_autoptr(FlValue) is_done =
        fl_value_new_bool(copy(fl_method_call_get_args(call)));
    respond(call, is_done);
  } else if (strcmp(method, "take") == 0) {
    g_autoptr(FlValue) file = file_value(self->waiting);
    g_clear_pointer(&self->waiting, g_free);
    respond(call, file);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

void drop_cb(GtkWidget*, GdkDragContext*, gint, gint,
             GtkSelectionData* selection, guint, guint, gpointer data) {
  Pictures* self = static_cast<Pictures*>(data);
  g_auto(GStrv) uris = gtk_selection_data_get_uris(selection);
  gchar* path = first_file(uris);
  if (path == nullptr) return;
  g_free(self->waiting);
  self->waiting = path;
  fl_method_channel_invoke_method(self->channel, "arrive", nullptr, nullptr,
                                  nullptr, nullptr);
}

}  // namespace

void pictures_listen(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  Pictures* self = g_new0(Pictures, 1);
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "app.rooklab/pictures", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb, self,
                                            nullptr);

  GtkWidget* widget = GTK_WIDGET(view);
  gtk_drag_dest_set(widget, GTK_DEST_DEFAULT_ALL, nullptr, 0, GDK_ACTION_COPY);
  gtk_drag_dest_add_uri_targets(widget);
  g_signal_connect(widget, "drag-data-received", G_CALLBACK(drop_cb), self);
  g_object_set_data_full(G_OBJECT(view), "pictures", self, pictures_free);
}
