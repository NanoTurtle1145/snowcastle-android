package com.snowcastle.snowcam;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.Log;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.TextView;
import android.widget.Toast;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends Activity implements SurfaceHolder.Callback {
    static { System.loadLibrary("snowcam"); }

    private static final int WIDTH = 720, HEIGHT = 1280;
    private static final int GOLD = 0xffffd45c;
    private static final int FILL = FrameLayout.LayoutParams.MATCH_PARENT;
    private static native void nativeStart(Surface surface);
    private static native void nativeStop();
    private static native boolean nativeGetFrame(Bitmap bitmap, int width, int height);

    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final Handler ui = new Handler(Looper.getMainLooper());
    private FrameLayout root;
    private SurfaceView preview;
    private View grid, flash, shutter;
    private ImageView thumbnail, review;
    private TextView timer, mode, countdown;
    private SharedPreferences preferences;
    private Bitmap latest;
    private boolean saving, resumed, streaming;
    private int delay, remaining;
    private final Runnable tick = () -> {
        remaining--;
        countDown();
    };

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private void place(View view, int width, int height, int gravity, int side, int vertical) {
        FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(
                width == FILL ? FILL : dp(width), height == FILL ? FILL : dp(height), gravity);
        params.setMargins(dp(side), dp(vertical), dp(side), dp(vertical));
        root.addView(view, params);
    }

    private GradientDrawable pill(int color, int radius, int stroke) {
        GradientDrawable background = new GradientDrawable();
        background.setCornerRadius(dp(radius));
        background.setColor(color);
        if (stroke > 0) background.setStroke(dp(stroke), Color.WHITE);
        return background;
    }

    private TextView label(String text, int size, int color) {
        TextView label = new TextView(this);
        label.setText(text);
        label.setTextSize(size);
        label.setTextColor(color);
        label.setGravity(Gravity.CENTER);
        label.setShadowLayer(4, 0, 1, 0x66000000);
        return label;
    }

    private void shade(int edge, int height, GradientDrawable.Orientation direction) {
        View shade = new View(this);
        shade.setBackground(new GradientDrawable(direction, new int[]{0xe6000000, 0x00000000}));
        place(shade, FILL, height, edge, 0, 0);
    }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        preferences = getSharedPreferences("camera", MODE_PRIVATE);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().setDecorFitsSystemWindows(false);
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        preview = new SurfaceView(this);
        preview.getHolder().addCallback(this);
        place(preview, FILL, FILL, Gravity.CENTER, 0, 0);
        root.addOnLayoutChangeListener((view, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom) -> {
            int width = Math.min(view.getWidth(), view.getHeight() * WIDTH / HEIGHT);
            int height = width * HEIGHT / WIDTH;
            FrameLayout.LayoutParams params = (FrameLayout.LayoutParams) preview.getLayoutParams();
            if (params.width != width || params.height != height) {
                params.width = width;
                params.height = height;
                preview.setLayoutParams(params);
                grid.setLayoutParams(new FrameLayout.LayoutParams(width, height, Gravity.CENTER));
            }
        });
        grid = new View(this) {
            private final Paint lines = new Paint();
            @Override protected void onDraw(Canvas canvas) {
                lines.setColor(0x75ffffff);
                lines.setStrokeWidth(dp(1) * 0.6f);
                for (int part = 1; part < 3; part++) {
                    float column = getWidth() * part / 3f;
                    float row = getHeight() * part / 3f;
                    canvas.drawLine(column, 0, column, getHeight(), lines);
                    canvas.drawLine(0, row, getWidth(), row, lines);
                }
            }
        };
        grid.setVisibility(View.INVISIBLE);
        place(grid, FILL, FILL, Gravity.CENTER, 0, 0);
        shade(Gravity.TOP, 130, GradientDrawable.Orientation.TOP_BOTTOM);
        shade(Gravity.BOTTOM, 230, GradientDrawable.Orientation.BOTTOM_TOP);

        int top = Gravity.TOP, bottom = Gravity.BOTTOM;
        TextView title = label("SnowCam", 20, Color.WHITE);
        title.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        place(title, 100, 44, top | Gravity.START, 16, 20);
        TextView ratio = label("9 : 16", 14, Color.WHITE);
        place(ratio, 60, 44, top | Gravity.CENTER_HORIZONTAL, 0, 20);
        TextView gridButton = label("网格", 14, Color.WHITE);
        gridButton.setBackground(pill(0x66000000, 22, 0));
        gridButton.setOnClickListener(view -> {
            boolean show = grid.getVisibility() != View.VISIBLE;
            grid.setVisibility(show ? View.VISIBLE : View.INVISIBLE);
            gridButton.setTextColor(show ? GOLD : Color.WHITE);
        });
        place(gridButton, 68, 44, top | Gravity.END, 20, 20);

        mode = label("照片", 15, GOLD);
        mode.setLetterSpacing(0.12f);
        place(mode, FILL, 36, bottom, 0, 134);
        countdown = label("", 72, Color.WHITE);
        place(countdown, FILL, 110, Gravity.CENTER, 0, 0);
        thumbnail = new ImageView(this);
        thumbnail.setBackground(pill(0x88000000, 14, 1));
        thumbnail.setClipToOutline(true);
        thumbnail.setScaleType(ImageView.ScaleType.CENTER_CROP);
        thumbnail.setImageResource(android.R.drawable.ic_menu_gallery);
        thumbnail.setContentDescription("查看最近一张照片");
        thumbnail.setOnClickListener(view -> showPhoto());
        place(thumbnail, 52, 52, bottom | Gravity.START, 36, 62);
        timer = label("定时", 14, Color.WHITE);
        timer.setBackground(pill(0x88000000, 26, 0));
        timer.setOnClickListener(view -> {
            if (remaining > 0) return;
            delay = delay == 0 ? 3 : delay == 3 ? 10 : 0;
            timer.setText(delay == 0 ? "定时" : delay + " 秒");
            timer.setTextColor(delay == 0 ? Color.WHITE : GOLD);
        });
        place(timer, 56, 52, bottom | Gravity.END, 34, 62);

        shutter = new FrameLayout(this);
        shutter.setBackground(pill(Color.TRANSPARENT, 44, 3));
        View center = new View(this);
        center.setBackground(pill(Color.WHITE, 36, 0));
        ((FrameLayout) shutter).addView(center, new FrameLayout.LayoutParams(dp(70), dp(70), Gravity.CENTER));
        shutter.setContentDescription("拍照");
        shutter.setOnClickListener(view -> trigger());
        place(shutter, 86, 86, bottom | Gravity.CENTER_HORIZONTAL, 0, 45);
        flash = new View(this);
        flash.setBackgroundColor(Color.WHITE);
        flash.setAlpha(0);
        place(flash, FILL, FILL, Gravity.CENTER, 0, 0);
        review = new ImageView(this);
        review.setBackgroundColor(Color.BLACK);
        review.setVisibility(View.GONE);
        review.setContentDescription("点按返回取景");
        review.setOnClickListener(view -> dismissPhoto());
        place(review, FILL, FILL, Gravity.CENTER, 0, 0);
        setContentView(root);
        String saved = preferences.getString("last", null);
        if (saved != null) worker.execute(() -> {
            try (InputStream input = getContentResolver().openInputStream(Uri.parse(saved))) {
                Bitmap photo = BitmapFactory.decodeStream(input);
                if (photo != null) ui.post(() -> updatePhoto(photo));
            } catch (IOException | SecurityException ignored) {
                preferences.edit().remove("last").apply();
            }
        });
    }

    private void updatePhoto(Bitmap photo) {
        latest = photo;
        thumbnail.setImageBitmap(photo);
    }

    private void showPhoto() {
        if (latest == null) {
            toast("拍照后可在这里回看");
            return;
        }
        cancelTimer();
        review.setImageBitmap(latest);
        review.setVisibility(View.VISIBLE);
        preview.setVisibility(View.INVISIBLE);
        toast("轻触返回取景");
    }

    private void dismissPhoto() {
        review.setVisibility(View.GONE);
        review.setImageDrawable(null);
        preview.setVisibility(View.VISIBLE);
    }

    private void trigger() {
        if (saving || !streaming || review.isShown()) return;
        if (remaining > 0) {
            cancelTimer();
            return;
        }
        remaining = delay;
        countDown();
    }

    private void cancelTimer() {
        ui.removeCallbacks(tick);
        remaining = 0;
        countdown.setText("");
    }

    private void countDown() {
        if (remaining > 0) {
            countdown.setText(String.valueOf(remaining));
            ui.postDelayed(tick, 1000);
            return;
        }
        countdown.setText("");
        Bitmap photo = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888);
        if (!nativeGetFrame(photo, WIDTH, HEIGHT)) {
            toast("没有收到画面，请检查后置相机和手电筒");
            return;
        }
        saving = true;
        mode.setText("正在保存");
        shutter.setAlpha(0.55f);
        flash.setAlpha(0.55f);
        flash.animate().alpha(0).setDuration(160).start();
        worker.execute(() -> {
            try {
                Uri uri = savePhoto(photo);
                preferences.edit().putString("last", uri.toString()).apply();
                ui.post(() -> {
                    updatePhoto(photo);
                    toast("已保存到 DCIM/SnowCam");
                });
            } catch (Exception error) {
                Log.e("SnowCam", "Save failed", error);
                ui.post(() -> toast("保存失败，请检查相册服务和存储空间"));
            } finally {
                ui.post(() -> {
                    saving = false;
                    shutter.setAlpha(1);
                    mode.setText("照片");
                });
            }
        });
    }

    private Uri savePhoto(Bitmap photo) throws IOException {
        ContentResolver resolver = getContentResolver();
        Date now = new Date();
        String name = new SimpleDateFormat("'SnowCam_'yyyyMMdd_HHmmss_SSS'.jpg'", Locale.US).format(now);
        ContentValues values = new ContentValues();
        values.put(MediaStore.Images.Media.DISPLAY_NAME, name);
        values.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
        values.put(MediaStore.Images.Media.DATE_TAKEN, now.getTime());
        values.put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_DCIM + "/SnowCam");
        values.put(MediaStore.Images.Media.IS_PENDING, 1);
        Uri uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values);
        if (uri == null) throw new IOException("MediaStore insert failed");
        boolean published = false;
        try {
            try (OutputStream output = resolver.openOutputStream(uri)) {
                if (output == null || !photo.compress(Bitmap.CompressFormat.JPEG, 95, output))
                    throw new IOException("JPEG write failed");
            }
            values.clear();
            values.put(MediaStore.Images.Media.IS_PENDING, 0);
            if (resolver.update(uri, values, null, null) != 1)
                throw new IOException("MediaStore publish failed");
            published = true;
            return uri;
        } finally {
            if (!published) resolver.delete(uri, null, null);
        }
    }

    private void toast(String message) {
        if (resumed) Toast.makeText(this, message, Toast.LENGTH_SHORT).show();
    }

    @Override public boolean onKeyDown(int key, KeyEvent event) {
        if (key == KeyEvent.KEYCODE_VOLUME_UP || key == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (event.getRepeatCount() == 0) trigger();
            return true;
        }
        return super.onKeyDown(key, event);
    }

    private void startPreview() {
        if (!resumed || streaming || !preview.isShown() || !preview.getHolder().getSurface().isValid()) return;
        nativeStart(preview.getHolder().getSurface());
        streaming = true;
    }

    private void stopPreview() {
        cancelTimer();
        if (streaming) nativeStop();
        streaming = false;
    }

    @Override protected void onResume() {
        super.onResume();
        resumed = true;
        WindowInsetsController controller = getWindow().getInsetsController();
        controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        controller.hide(WindowInsets.Type.systemBars());
        startPreview();
    }

    @Override protected void onPause() {
        resumed = false;
        stopPreview();
        super.onPause();
    }

    @Override public void surfaceCreated(SurfaceHolder holder) { startPreview(); }
    @Override public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {}
    @Override public void surfaceDestroyed(SurfaceHolder holder) { stopPreview(); }
    @Override protected void onDestroy() {
        worker.shutdown();
        super.onDestroy();
    }
}
