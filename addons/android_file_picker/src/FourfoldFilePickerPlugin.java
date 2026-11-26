package com.fourfold.androidfilepicker;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ContentResolver;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.OpenableColumns;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;

public final class FourfoldFilePickerPlugin extends GodotPlugin {
    private static final int AUDIO_REQUEST = 4101;
    private static final int CHART_REQUEST = 4102;
    private static final long MAX_AUDIO_BYTES = 128L * 1024L * 1024L;
    private static final long MAX_CHART_BYTES = 2L * 1024L * 1024L;

    private volatile int pendingRequest;
    private volatile String pendingKind;

    public FourfoldFilePickerPlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "FourfoldFilePicker";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        return new HashSet<>(Arrays.asList(
                new SignalInfo("file_selected", String.class, String.class, String.class),
                new SignalInfo("file_picker_error", String.class, String.class)));
    }

    @UsedByGodot
    public void pickAudioFile() {
        launchPicker("audio", AUDIO_REQUEST, "audio/*");
    }

    @UsedByGodot
    public void pickChartFile() {
        launchPicker("chart", CHART_REQUEST, "*/*");
    }

    private void launchPicker(String kind, int requestCode, String mimeType) {
        Activity activity = getActivity();
        if (activity == null) {
            emitError(kind, "Android activity is unavailable.");
            return;
        }
        if (pendingRequest != 0) {
            emitError(kind, "Another file selection is already open.");
            return;
        }

        pendingRequest = requestCode;
        pendingKind = kind;
        runOnUiThread(() -> {
            try {
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType(mimeType);
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                if ("chart".equals(kind)) {
                    intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[]{"application/json", "text/plain"});
                } else {
                    intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[]{
                            "audio/mpeg", "audio/ogg", "audio/wav", "audio/x-wav"
                    });
                }
                activity.startActivityForResult(intent, requestCode);
            } catch (ActivityNotFoundException | SecurityException | IllegalStateException exception) {
                pendingRequest = 0;
                pendingKind = null;
                emitError(kind, exception.getMessage());
            }
        });
    }

    @Override
    public void onMainActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode != AUDIO_REQUEST && requestCode != CHART_REQUEST) {
            return;
        }

        String kind = pendingKind;
        pendingRequest = 0;
        pendingKind = null;
        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            return;
        }

        Uri uri = data.getData();
        new Thread(() -> copySelectedFile(kind, uri), "FourfoldFileImport").start();
    }

    private void copySelectedFile(String kind, Uri uri) {
        Activity activity = getActivity();
        if (activity == null) {
            emitError(kind, "Android activity is unavailable.");
            return;
        }

        try {
            ContentResolver resolver = activity.getContentResolver();
            String displayName = queryDisplayName(resolver, uri);
            if ("chart".equals(kind) && !displayName.toLowerCase().endsWith(".json")) {
                throw new IOException("Select a .json beatmap.");
            }
            long maximumBytes = "audio".equals(kind) ? MAX_AUDIO_BYTES : MAX_CHART_BYTES;
            File destination = new File(
                    activity.getCacheDir(),
                    "fourfold_" + UUID.randomUUID() + "_" + sanitizeFileName(displayName));
            copyWithLimit(resolver, uri, destination, maximumBytes);
            runOnRenderThread(() -> emitSignal("file_selected", kind, destination.getAbsolutePath(), displayName));
        } catch (IOException | SecurityException | IllegalArgumentException exception) {
            String message = exception.getMessage();
            emitError(kind, message == null ? "The selected file could not be read." : message);
        }
    }

    private String queryDisplayName(ContentResolver resolver, Uri uri) {
        try (Cursor cursor = resolver.query(uri, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
            if (cursor != null && cursor.moveToFirst()) {
                int column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                if (column >= 0) {
                    String name = cursor.getString(column);
                    if (name != null && !name.isEmpty()) {
                        return name;
                    }
                }
            }
        }
        String fallback = uri.getLastPathSegment();
        return fallback == null || fallback.isEmpty() ? "imported_file" : fallback;
    }

    private String sanitizeFileName(String fileName) {
        String safeName = new File(fileName).getName().replaceAll("[^A-Za-z0-9._-]", "_");
        if (safeName.isEmpty() || ".".equals(safeName) || "..".equals(safeName)) {
            return "imported_file";
        }
        return safeName.length() > 120 ? safeName.substring(safeName.length() - 120) : safeName;
    }

    private void copyWithLimit(ContentResolver resolver, Uri uri, File destination, long maximumBytes)
            throws IOException {
        boolean completed = false;
        try {
            try (InputStream input = resolver.openInputStream(uri);
                 FileOutputStream output = new FileOutputStream(destination)) {
                if (input == null) {
                    throw new IOException("Android could not open the selected file.");
                }
                byte[] buffer = new byte[64 * 1024];
                long totalBytes = 0;
                int count;
                while ((count = input.read(buffer)) != -1) {
                    totalBytes += count;
                    if (totalBytes > maximumBytes) {
                        throw new IOException("File exceeds the import limit of "
                                + (maximumBytes / (1024 * 1024)) + " MB.");
                    }
                    output.write(buffer, 0, count);
                }
            }
            completed = true;
        } finally {
            if (!completed && destination.exists() && !destination.delete()) {
                android.util.Log.w(getPluginName(), "Could not remove a partial imported file.");
            }
        }
    }

    private void emitError(String kind, String message) {
        String safeMessage = message == null || message.isEmpty() ? "File import failed." : message;
        runOnRenderThread(() -> emitSignal("file_picker_error", kind, safeMessage));
    }
}
