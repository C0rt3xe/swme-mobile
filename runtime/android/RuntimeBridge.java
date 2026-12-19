package studio.swme;
import java.nio.charset.StandardCharsets;
import android.util.Base64;

public final class RuntimeBridge {
    private RuntimeBridge(){}
    static { System.loadLibrary("swme_host"); }
    private static final ThreadLocal<Long> context = new ThreadLocal<>();
    private static native long init(byte[] bootstrap, byte[] script);
    private static native byte[] step(long ctx, byte[] payload);
    private static native void release(long ctx);
    private static native long encoder(int rate);
    private static native boolean feed(long ctx, byte[] data);
    private static native byte[] finish(long ctx, boolean abort);
    private static final ThreadLocal<Long> audio = new ThreadLocal<>();
    public static boolean begin(String boot, String source) {
        if (context.get()!=null) return false;
        long id=init(boot.getBytes(StandardCharsets.UTF_8),source.getBytes(StandardCharsets.UTF_8));
        if(id==0)return false;
        context.set(id); return true;
    }
    public static String render(String s){
        Long id=context.get();
        if(id==null) return "";
        byte[] data=step(id,s.getBytes(StandardCharsets.UTF_8));
        return data==null ? "" : new String(data,StandardCharsets.UTF_8);
    }
    public static void shutdown(){
        Long id=context.get();
        context.remove();
        if(id!=null)release(id);
    }
    public static boolean startAudio(int rate){
        if(audio.get()!=null)return false;
        long id=encoder(rate);
        if(id==0)return false;
        audio.set(id);return true;
    }
    public static boolean appendAudio(String s){
        Long id=audio.get();
        return id!=null && feed(id,Base64.decode(s,Base64.NO_WRAP));
    }
    public static String endAudio(boolean abort){
        Long id=audio.get();audio.remove();
        if(id==null)return "";
        byte[] data=finish(id,abort);
        return data==null?"":Base64.encodeToString(data,Base64.NO_WRAP);
    }
}
