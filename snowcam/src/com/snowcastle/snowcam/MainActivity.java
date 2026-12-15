package com.snowcastle.snowcam;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.View;
import android.view.SurfaceView;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

public class MainActivity extends Activity implements SurfaceHolder.Callback {
    static { System.loadLibrary("snowcam"); }

    private static final int W = 1280, H = 720;
    private static native void nativeStart(Surface s);
    private static native void nativeStop();
    private static native boolean nativeGetFrame(Bitmap b, int w, int h);

    private SurfaceView surfaceView;
    private TextView status;
    private Bitmap frame;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private int photoCount = 0;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        DisplayMetrics dm = getResources().getDisplayMetrics();
        int previewH = (int) (dm.widthPixels * (float) H / W);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);

        surfaceView = new SurfaceView(this);
        surfaceView.getHolder().addCallback(this);
        FrameLayout.LayoutParams svlp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, previewH, Gravity.TOP);
        root.addView(surfaceView, svlp);

        status = new TextView(this);
        status.setText("SnowCam · 后置 1280×720\n轻触画面拍照");
        status.setTextColor(Color.WHITE);
        status.setTextSize(16);
        status.setShadowLayer(4, 0, 0, Color.BLACK);
        status.setPadding(24, 24, 24, 24);
        status.setBackgroundColor(0x66000000);
        FrameLayout.LayoutParams tlp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM);
        root.addView(status, tlp);

        View.OnClickListener tap = new View.OnClickListener() {
            @Override public void onClick(View v) { capture(); }
        };
        surfaceView.setOnClickListener(tap);
        root.setOnClickListener(tap);

        setContentView(root);
        frame = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888);
    }

    private void capture() {
        if (!nativeGetFrame(frame, W, H)) {
            toast("还没有收到画面");
            return;
        }
        try {
            File dir = getExternalFilesDir("photos");
            if (dir == null) dir = new File(getFilesDir(), "photos");
            if (!dir.exists()) dir.mkdirs();
            String name = "SnowCam_" + new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(new Date()) + ".jpg";
            File f = new File(dir, name);
            FileOutputStream os = new FileOutputStream(f);
            frame.compress(Bitmap.CompressFormat.JPEG, 92, os);
            os.close();
            photoCount++;
            String path = f.getAbsolutePath();
            status.setText("已保存 " + photoCount + " 张\n" + path);
            toast("已保存: " + path);
        } catch (Exception e) {
            toast("保存失败: " + e);
        }
    }

    private void toast(String s) {
        Toast.makeText(this, s, Toast.LENGTH_SHORT).show();
    }

    @Override public void surfaceCreated(SurfaceHolder holder) { nativeStart(holder.getSurface()); }
    @Override public void surfaceChanged(SurfaceHolder holder, int format, int w, int h) {}
    @Override public void surfaceDestroyed(SurfaceHolder holder) { nativeStop(); }
    @Override protected void onDestroy() { nativeStop(); super.onDestroy(); }
}
