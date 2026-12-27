// Is the Mimic's dead body cut off? A corpse is drawn into a small picture (zombie.core.skinnedmodel.DeadBodyAtlas, 42.23); its size and
// place come from the bones. For a body that keeps the pose it died in the game works the bones out by itself: without Dummy01, then a
// quarter turn round X and half a turn round Y (LWJGL rotate, which here turns the place as well). This repeats that with the game's own
// importer and matrices, and compares it with where the body is really drawn. Run by tools/sim/corpse.sh.
// Arguments: the clip, and a text file with the skinned body, one point a line, in the space of the .x files.
import java.nio.file.*;
import java.util.*;
import org.lwjgl.util.vector.*;
import zombie.core.skinnedmodel.animation.*;
import zombie.core.skinnedmodel.model.SkinningData;
import zombie.core.skinnedmodel.model.jassimp.*;
import jassimp.*;
import java.lang.reflect.*;

public class Corpse {
    static Object field(Object o, String name) throws Exception { Field f = o.getClass().getDeclaredField(name); f.setAccessible(true); return f.get(o); }
    static Object load(String file, JAssImpImporter.LoadMode mode, SkinningData to) throws Exception {
        ProcessedAiSceneParams p = ProcessedAiSceneParams.create();
        p.scene = Jassimp.importFile(file, EnumSet.of(AiPostProcessSteps.MAKE_LEFT_HANDED, AiPostProcessSteps.REMOVE_REDUNDANT_MATERIALS));
        p.mode = mode; p.skinnedTo = to;
        return field(ProcessedAiScene.process(p), "skeleton");
    }
    static final double DOTS = 1024 / (2 * 42.75 / Math.sqrt(2048));
    static double[] on(double x, double y, double z, double turn) {          // calcMatrices: turned by the angle, tipped by 30 degrees
        double X = x * Math.cos(turn) + z * Math.sin(turn), Z = z * Math.cos(turn) - x * Math.sin(turn);
        return new double[] { -X * DOTS, (y * Math.cos(Math.PI / 6) - Z * Math.sin(Math.PI / 6)) * DOTS };
    }
    static void box(double[] b, double[] p) { b[0] = Math.min(b[0], p[0]); b[1] = Math.max(b[1], p[0]); b[2] = Math.min(b[2], p[1]); b[3] = Math.max(b[3], p[1]); }
    static double[] none() { return new double[] { 9e9, -9e9, 9e9, -9e9 }; }

    @SuppressWarnings("unchecked")
    public static void main(String[] a) throws Exception {
        JAssImpImporter.Init();
        Object body = load("media/models_X/Skinned/MaleBody.x", JAssImpImporter.LoadMode.Normal, null);
        HashMap<String, Integer> bones = (HashMap<String, Integer>) field(body, "boneIndices");
        List<Integer> up = (List<Integer>) field(body, "skeletonHierarchy");
        SkinningData data = new SkinningData((HashMap<String, AnimationClip>) field(body, "clips"), (List<Matrix4f>) field(body, "bindPose"),
            (List<Matrix4f>) field(body, "invBindPose"), (List<Matrix4f>) field(body, "skinOffsetMatrices"), up, bones);
        AnimationClip c = ((HashMap<String, AnimationClip>) field(load(a[0], JAssImpImporter.LoadMode.AnimationOnly, data), "clips")).values().iterator().next();
        int n = up.size(), dummy = bones.get("Dummy01"), bip = bones.get("Bip01"), pelvis = bones.get("Bip01_Pelvis"), td = bones.getOrDefault("Translation_Data", -1);
        BoneTransform[] local = new BoneTransform[n];
        Matrix4f[] real = new Matrix4f[n], seen = new Matrix4f[n];
        for (int i = 0; i < n; i++) {
            local[i] = BoneTransform.alloc();
            Keyframe k = null; for (Keyframe f : c.getBoneFramesAt(i)) if (k == null || f.time > k.time) k = f;
            if (k != null) local[i].set(k.position, k.rotation, new Vector3f(1, 1, 1));
            real[i] = new Matrix4f(); seen[i] = new Matrix4f();
            if (up.get(i) < 0) local[i].getMatrix(real[i]); else BoneTransform.mul(local[i], real[up.get(i)], real[i]);
        }
        boolean[] skip = new boolean[n]; Arrays.fill(skip, true);
        local[bip].getMatrix(seen[bip]); BoneTransform.mul(local[pelvis], seen[bip], seen[pelvis]);
        float px = seen[pelvis].m03, py = seen[pelvis].m13, pz = seen[pelvis].m23;
        for (int i = 0; i < n; i++) if (i != dummy && i != bip && i != pelvis && i != td && up.get(i) >= 0 && up.get(i) != dummy && up.get(i) != bip) { skip[i] = false; BoneTransform.mul(local[i], seen[up.get(i)], seen[i]); }
        for (int i = 0; i < n; i++) if (!skip[i]) { seen[i].rotate((float) (Math.PI / 2), new Vector3f(1, 0, 0)); seen[i].rotate((float) Math.PI, new Vector3f(0, 1, 0)); }
        System.out.printf("Dummy01 %s%npelvis: drawn at %.3f %.3f %.3f, measured from %.3f %.3f %.3f%n", real[dummy].toString().trim().replace("\n", " | "), real[pelvis].m03, real[pelvis].m13, real[pelvis].m23, px, py, pz);
        for (String b : new String[] { "Bip01_Head", "Bip01_L_Foot", "Bip01_R_Hand" }) { int i = bones.get(b); System.out.printf("%-13s drawn %.3f %.3f %.3f  measured %.3f %.3f %.3f%n", b, real[i].m03, real[i].m13, real[i].m23, seen[i].m03, seen[i].m13, seen[i].m23); }
        // the importer keeps the .x space, so the points fit the bones as they are
        List<double[]> skin = new ArrayList<>();
        for (String l : Files.readAllLines(Path.of(a[1]))) { String[] s = l.trim().split(" "); skin.add(new double[] { Double.parseDouble(s[0]), Double.parseDouble(s[1]), Double.parseDouble(s[2]) }); }
        double off = 9e9; int head = bones.get("Bip01_Head"); for (double[] p : skin) off = Math.min(off, Math.hypot(Math.hypot(p[0] - real[head].m03, p[1] - real[head].m13), p[2] - real[head].m23));
        System.out.printf("nearest skin to the head bone: %.3f%n", off);
        int bad = 0; double spare = 9e9;
        for (int d = 0; d < 16; d++) {
            double t = d * Math.PI / 8; double[] m = none(), v = none(), rel = on(px, py, pz, t);
            for (int i = 0; i < n; i++) if (!skip[i]) { double[] p = on(seen[i].m03, seen[i].m13, seen[i].m23, t); box(m, new double[] { p[0] - rel[0], p[1] - rel[1] }); }
            for (double[] p : skin) box(v, on(p[0], p[1], p[2], t));
            StringBuilder s = new StringBuilder(String.format("%5.1f deg", d * 22.5)); boolean cut = false;
            for (int i = 0; i < 4; i += 2) {
                double mid = (m[i] + m[i + 1]) / 2, half = (m[i + 1] - m[i]) / 2;
                double from = Math.max(0, Math.floor((512 - half - 128) / 128) * 128), to = Math.min(1024, Math.ceil((512 + half + 128) / 128) * 128), lo = v[i] - mid + 512, hi = v[i + 1] - mid + 512;
                boolean out = lo < from || hi > to; cut |= out; spare = Math.min(spare, Math.min(lo - from, to - hi));
                s.append(String.format("   %s: body %4.0f..%4.0f in %4.0f..%4.0f%s", i == 0 ? "across" : "down", lo, hi, from, to, out ? " CUT" : ""));
            }
            if (cut) bad++;
            System.out.println(s);
        }
        System.out.printf("least room to an edge: %.0f dots%n", spare);
        if (spare < 80 && bad == 0) { System.out.println("FAIL: less than 80 dots of room"); System.exit(1); }      // 31 were not enough (test DD3, batch 23)
        System.out.println(bad == 0 ? "the dead body is whole in all 16 directions" : "FAIL: the dead body is cut off in " + bad + " of 16 directions");
        if (bad > 0) System.exit(1);
    }
}
