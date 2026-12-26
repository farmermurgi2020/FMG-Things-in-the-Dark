// Loads animation files the way the game does (its own importer, the vanilla body's bones) and says where the bones the Mimic
// uses for its jaw and fingertips end up. Run by tools/sim/clips.sh with the game folder as working directory.
import java.io.File;
import java.lang.reflect.*;
import java.util.*;
import jassimp.*;
import org.lwjgl.util.vector.*;
import zombie.core.skinnedmodel.animation.*;
import zombie.core.skinnedmodel.model.SkinningData;
import zombie.core.skinnedmodel.model.jassimp.*;

public class Clips {
    static Object field(Object o, String name) throws Exception {
        Field f = o.getClass().getDeclaredField(name);
        f.setAccessible(true);
        return f.get(o);
    }

    static Object load(String file, JAssImpImporter.LoadMode mode, SkinningData to) throws Exception {
        AiScene scene = Jassimp.importFile(file, EnumSet.of(AiPostProcessSteps.MAKE_LEFT_HANDED, AiPostProcessSteps.REMOVE_REDUNDANT_MATERIALS));
        ProcessedAiSceneParams p = ProcessedAiSceneParams.create();
        p.scene = scene;
        p.mode = mode;
        p.skinnedTo = to;
        return field(ProcessedAiScene.process(p), "skeleton");
    }

    static Keyframe at(AnimationClip c, int bone, float t) {
        Keyframe best = null;
        for (Keyframe k : c.getBoneFramesAt(bone)) if (best == null || Math.abs(k.time - t) < Math.abs(best.time - t)) best = k;
        return best;
    }

    static org.joml.Matrix4f world(AnimationClip c, List<Integer> up, int bone, float t) {
        Keyframe k = at(c, bone, t);
        org.joml.Matrix4f m = new org.joml.Matrix4f();
        if (k != null) m.translationRotateScale(k.position.x, k.position.y, k.position.z, k.rotation.x, k.rotation.y, k.rotation.z, k.rotation.w, 1, 1, 1);
        int parent = up.get(bone);
        return parent < 0 ? m : world(c, up, parent, t).mul(m);
    }

    @SuppressWarnings("unchecked")
    public static void main(String[] a) throws Exception {
        JAssImpImporter.Init();
        Object body = load("media/models_X/Skinned/MaleBody.x", JAssImpImporter.LoadMode.Normal, null);
        HashMap<String, Integer> bones = (HashMap<String, Integer>) field(body, "boneIndices");
        List<Integer> up = (List<Integer>) field(body, "skeletonHierarchy");
        SkinningData data = new SkinningData((HashMap<String, AnimationClip>) field(body, "clips"), (List<Matrix4f>) field(body, "bindPose"),
            (List<Matrix4f>) field(body, "invBindPose"), (List<Matrix4f>) field(body, "skinOffsetMatrices"), up, bones);
        String[][] pairs = { { "Bip01_BackPack", "Bip01_Head" }, { "Bip01_Prop2", "Bip01_L_Hand" }, { "Bip01_Prop1", "Bip01_R_Hand" },
            { "Bip01_DressBack", "Bip01_L_Hand" }, { "Bip01_DressBack02", "Bip01_R_Hand" } };
        int files = 0, bad = 0;
        for (String dir : a) for (File f : Objects.requireNonNull(new File(dir).listFiles((d, n) -> n.toLowerCase().endsWith(".x")))) {
            files++;
            HashMap<String, AnimationClip> clips = (HashMap<String, AnimationClip>) field(load(f.getPath(), JAssImpImporter.LoadMode.AnimationOnly, data), "clips");
            if (clips.isEmpty()) { bad++; System.out.println("NO CLIP " + f.getName()); }
            for (Map.Entry<String, AnimationClip> e : clips.entrySet()) {
                StringBuilder s = new StringBuilder(String.format("%-55s %5.2f s", e.getKey(), e.getValue().getDuration()));
                for (String[] p : pairs) {
                    float lo = 9e9f, hi = 0;
                    for (int i = 0; i <= 8; i++) {
                        float t = e.getValue().getDuration() * i / 8;
                        float d = world(e.getValue(), up, bones.get(p[0]), t).getTranslation(new org.joml.Vector3f())
                            .distance(world(e.getValue(), up, bones.get(p[1]), t).getTranslation(new org.joml.Vector3f()));
                        lo = Math.min(lo, d);
                        hi = Math.max(hi, d);
                    }
                    s.append(String.format("  %s-%s %.3f..%.3f", p[0].substring(6), p[1].substring(6), lo, hi));
                }
                System.out.println(s);
            }
        }
        System.out.println(files + " files, " + bad + " without a clip");
    }
}
