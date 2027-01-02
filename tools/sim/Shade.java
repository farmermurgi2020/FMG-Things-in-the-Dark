// Draws the Mimic with its own shader on this PC's graphics card, without the game: proves the shader compiles and shows what it does.
// Run by tools/sim/shade.sh: <shaders folder> <poses.bin> <skin.png> <out.png>. Each row a light (day, dusk, night), each column a pose.
// SHOT="turn,tilt,size,middle,void" (void 0: the body alone, 1: with its flames, 2: only the pool) (environment): one row instead, for pictures: bright light, see-through background; size in pixels per unit.
import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.*;
import java.nio.file.*;
import javax.imageio.ImageIO;
import org.lwjgl.BufferUtils;
import org.lwjgl.glfw.GLFW;
import org.lwjgl.opengl.*;
import static org.lwjgl.opengl.GL33.*;

// LIVE=<mimic.glsl of ThingsintheDark-Addon> with PLAIN: as with our Viewpoint add-on, the rows are moments 0.3 s apart.
// PLAIN="turn,height,far" (environment): as Project Viewpoint draws it, from so many tiles away and so high: its skin only, lit, see-through as a fine grid (tools/sim/plain.*).
// LAYER=1: the Mimic before things the game draws (owner, 2027-01-02: behind the clear edge of the fire a faded wall was missing). Rows: the floor and a faded wall
// drawn after the body; the floor and a solid wall; the floor alone. The run fails when too little of the faded wall is left where the fire is nearly clear.
public class Shade {
    static String source(Path file, String game) throws IOException {      // an include is looked for beside the file that asks for it
        if (file.startsWith(game)) game = file.getParent().toString();
        StringBuilder s = new StringBuilder();
        for (String line : Files.readAllLines(file)) {
            String t = line.trim();
            if (t.startsWith("#include ")) s.append(source(Path.of(game, t.substring(10, t.length() - 1) + ".h"), game));
            else s.append(line).append('\n');
        }
        return s.toString();
    }
    static float[] times(float[] m, float by) { for (int i = 0; i < 16; i++) m[i] *= by; return m; }
    static int unit(int type, String src, String name) {
        int id = glCreateShader(type); glShaderSource(id, src); glCompileShader(id);
        String log = glGetShaderInfoLog(id);
        if (!log.isBlank()) System.out.println(name + ": " + log);
        if (glGetShaderi(id, GL_COMPILE_STATUS) == 0) { System.out.println("FAIL " + name + " does not compile"); System.exit(1); }
        return id;
    }
    public static void main(String[] a) throws Exception {
        String game = "media/shaders", plain = System.getenv("PLAIN"), live = System.getenv("LIVE");
        GLFW.glfwInit(); GLFW.glfwWindowHint(GLFW.GLFW_VISIBLE, 0);
        long w = GLFW.glfwCreateWindow(64, 64, "", 0, 0); GLFW.glfwMakeContextCurrent(w); GL.createCapabilities();
        System.out.println(glGetString(GL_RENDERER));
        int prog = glCreateProgram();
        glAttachShader(prog, unit(GL_VERTEX_SHADER, source(plain == null ? Path.of(a[0], "FMGTitDMimicProbe.vert") : Path.of(a[4], "plain.vert"), game), "vert"));
        glAttachShader(prog, unit(GL_FRAGMENT_SHADER, source(plain == null ? Path.of(a[0], "FMGTitDMimicProbe.frag") : Path.of(a[4], "plain.frag"), game).replace("//LIVE", live == null ? "void addon(inout GBuffer g) {}" : "uniform vec2 shift; uniform vec4 mimicSize, mimicBodyOne, mimicBodyTwo, mimicBodyThree, mimicHeadOne, mimicHeadTwo, mimicHeadThree; uniform vec3 mimicEye, mimicAhead, mimicRight, mimicUp;\nvoid addon(inout GBuffer g) {\n" + Files.readString(Path.of(live)).replace("gl_FragCoord.xy / mimicSize", "(gl_FragCoord.xy - shift) / mimicSize") + "}\n"), "frag"));
        if (plain == null) for (String inc : new String[] { "util/math", "util/hueShift" }) glAttachShader(prog, unit(GL_FRAGMENT_SHADER, source(Path.of(game, inc + ".glsl"), game), inc));
        glLinkProgram(prog);
        if (glGetProgrami(prog, GL_LINK_STATUS) == 0) { System.out.println("FAIL link: " + glGetProgramInfoLog(prog)); System.exit(1); }
        System.out.println("compiled and linked");
        ByteBuffer d = ByteBuffer.wrap(Files.readAllBytes(Path.of(a[1]))).order(ByteOrder.LITTLE_ENDIAN);
        int poses = d.getInt(), points = d.getInt(), tris = d.getInt();
        float[] uv = new float[points * 2]; for (int i = 0; i < uv.length; i++) uv[i] = d.getFloat();
        int[] idx = new int[tris * 3]; for (int i = 0; i < idx.length; i++) idx[i] = d.getInt();
        float[] v = new float[points * 3], n = new float[points * 3], we = new float[points * 4], id = new float[points * 4]; for (float[] p : new float[][] { v, n, we, id }) for (int i = 0; i < p.length; i++) p[i] = d.getFloat();
        float[][] pal = new float[poses][960]; for (float[] p : pal) for (int i = 0; i < p.length; i++) p[i] = d.getFloat();
        BufferedImage im = ImageIO.read(new File(a[2])); int S = im.getWidth(); ByteBuffer px = BufferUtils.createByteBuffer(S * S * 4);
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) { int c = im.getRGB(x, y); if (live != null) { int q = c >>> 24; c = q << 24 | (c >> 16 & 255) * q / 255 << 16 | (c >> 8 & 255) * q / 255 << 8 | (c & 255) * q / 255; } px.put((byte) (c >> 16)).put((byte) (c >> 8)).put((byte) c).put((byte) (plain == null ? 255 : c >>> 24)); } px.flip();
        glBindTexture(GL_TEXTURE_2D, glGenTextures()); glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, S, S, 0, GL_RGBA, GL_UNSIGNED_BYTE, px); glGenerateMipmap(GL_TEXTURE_2D); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        String shot = System.getenv("SHOT"); float[] cam = new float[5]; if (shot != null) for (int i = 0; i < 5; i++) cam[i] = Float.parseFloat(shot.split(",")[i]);
        int C = shot == null ? 520 : Math.round(cam[2] * 2), H = shot == null ? 620 : C, W = C * poses, lights = shot == null ? 3 : 1;
        int fb = glGenFramebuffers(), col = glGenRenderbuffers(), dep = glGenRenderbuffers(); glBindFramebuffer(GL_FRAMEBUFFER, fb);
        glBindRenderbuffer(GL_RENDERBUFFER, col); glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8, W, H * lights); glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, col);
        glBindRenderbuffer(GL_RENDERBUFFER, dep); glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, W, H * lights); glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, dep);
        glUseProgram(prog); glEnable(GL_DEPTH_TEST); glDepthFunc(GL_LESS); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA); glEnable(GL_CULL_FACE); glCullFace(GL_FRONT);
        float[][] back = { { .55f, .57f, .5f }, { .2f, .21f, .22f }, { .05f, .055f, .07f } }; float[] amb = { .45f, .2f, .05f }, sun = { .6f, .2f, .02f };
        if (shot != null) { back[0] = new float[] { 0, 0, 0 }; amb[0] = .75f; sun[0] = 1.1f; glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA); int kept = 0; for (int i = 0; i < idx.length; i += 3) if (cam[4] > 1.5f ? uv[idx[i] * 2] > 1.5f && uv[idx[i] * 2] < 5.5f : uv[idx[i] * 2] < 1.5f || cam[4] > .5f && uv[idx[i] * 2] > 5.5f) { idx[kept] = idx[i]; idx[kept + 1] = idx[i + 1]; idx[kept + 2] = idx[i + 2]; kept += 3; } idx = java.util.Arrays.copyOf(idx, kept); }
        glEnable(GL_SCISSOR_TEST);
        boolean layer = System.getenv("LAYER") != null; int flat = 0, base = 0; java.nio.FloatBuffer corners = BufferUtils.createFloatBuffer(16);
        if (layer) {
            for (int i = 0; i < 3; i++) { back[i] = new float[] { .36f, .23f, .12f }; amb[i] = .3f; sun[i] = .2f; }
            flat = glCreateProgram();
            glAttachShader(flat, unit(GL_VERTEX_SHADER, "#version 330\nuniform vec4 at[4]; void main() { gl_Position = at[gl_VertexID]; }", "flat"));
            glAttachShader(flat, unit(GL_FRAGMENT_SHADER, "#version 330\nuniform vec4 is; out vec4 c; void main() { c = is; }", "flat")); glLinkProgram(flat);
        }
        for (int L = 0; L < lights; L++) for (int k = 0; k < poses; k++) {
            int X = k * C, Y = (lights - 1 - L) * H; glViewport(X, Y, C, H); glScissor(X, Y, C, H); glClearColor(back[L][0], back[L][1], back[L][2], shot == null ? 1 : 0); glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            org.joml.Matrix4f m = new org.joml.Matrix4f().ortho(-1.05f, 1.05f, -.67f, 1.83f, -10, 10).rotateX((float) Math.toRadians(30)).rotateY((float) Math.toRadians(k % 2 == 0 ? 200 : 45)).scale(-1, 1, 1);
            if (plain != null) { String[] q = plain.split(","); float far = Float.parseFloat(q[2]) / 1.5f, high = Float.parseFloat(q[1]) / 1.5f; m = new org.joml.Matrix4f().perspective((float) Math.toRadians(1.9 / far * 57.3), C / (float) H, .05f, 50).lookAt(0, high, far, 0, .62f, 0, 0, 1, 0).rotateY((float) Math.toRadians(Float.parseFloat(q[0]) + (k % 2 == 0 ? 0 : 55))).scale(-1, 1, 1); }
            if (shot != null) m = new org.joml.Matrix4f().ortho(-1, 1, cam[3] - 1, cam[3] + 1, -10, 10).rotateX((float) Math.toRadians(cam[1])).rotateY((float) Math.toRadians(cam[0])).scale(-1, 1, 1);
            if (live != null) {          // what the add-on's Lua tells it: everything in tiles, y up
                org.joml.Matrix4f back0 = new org.joml.Matrix4f(m).invert();
                org.joml.Vector3f e0 = back0.transformProject(new org.joml.Vector3f(0, 0, -1)), far1 = back0.transformProject(new org.joml.Vector3f(0, 0, 1));
                org.joml.Vector3f go = new org.joml.Vector3f(far1).sub(e0).normalize(), ri = back0.transformProject(new org.joml.Vector3f(1, 0, 1)).sub(far1).normalize(), hi = back0.transformProject(new org.joml.Vector3f(0, 1, 1)).sub(far1).normalize();
                float[] q = { Float.parseFloat(plain.split(",")[2]) / 1.5f, Float.parseFloat(plain.split(",")[1]) / 1.5f }; org.joml.Vector3f eye = new org.joml.Matrix4f().lookAt(0, q[1], q[0], 0, .62f, 0, 0, 1, 0).rotateY((float) Math.toRadians(Float.parseFloat(plain.split(",")[0]) + (k % 2 == 0 ? 0 : 55))).scale(-1, 1, 1).invert().transformPosition(new org.joml.Vector3f());
                glUniform2f(glGetUniformLocation(prog, "shift"), X, Y); glUniform4f(glGetUniformLocation(prog, "mimicSize"), C, H, (float) Math.tan(Math.toRadians(1.9 / q[0] * 57.3) / 2), 3 + L * .3f); glUniform3f(glGetUniformLocation(prog, "mimicEye"), eye.x * 1.5f, eye.y * 1.5f, eye.z * 1.5f);
                glUniform3f(glGetUniformLocation(prog, "mimicAhead"), go.x, go.y, go.z); glUniform3f(glGetUniformLocation(prog, "mimicRight"), ri.x, ri.y, ri.z); glUniform3f(glGetUniformLocation(prog, "mimicUp"), hi.x, hi.y, hi.z); glUniform4f(glGetUniformLocation(prog, "mimicBodyTwo"), 0, 0, 0, 2); glUniform4f(glGetUniformLocation(prog, "mimicHeadTwo"), 0, 1.15f * 1.5f, 0, 1);
            }
            glUniformMatrix4fv(glGetUniformLocation(prog, "ModelViewProjection"), false, times(m.get(new float[16]), live == null ? 1 : 1.5f));          // its w = how far away, in tiles
            glUniformMatrix4fv(glGetUniformLocation(prog, "MatrixPalette"), false, pal[k]);
            glUniform1f(glGetUniformLocation(prog, "Alpha"), 1); glUniform3f(glGetUniformLocation(prog, "TintColour"), 1, 1, 1); glUniform3f(glGetUniformLocation(prog, "AmbientColour"), amb[L], amb[L], amb[L]);
            for (int i = 0; i < 5; i++) { glUniform3f(glGetUniformLocation(prog, "Light" + i + "Direction"), .4f, 1, i == 0 ? .5f : -.5f); float c = i < 2 ? sun[L] : 0; glUniform3f(glGetUniformLocation(prog, "Light" + i + "Colour"), c, c, c); }
            org.joml.Vector3f away = new org.joml.Matrix4f(m).invert().transformDirection(new org.joml.Vector3f(0, 0, 1)); away.y = 0; away.normalize(); org.joml.Vector3f along = new org.joml.Vector3f(-away.z, 0, away.x);
            float[][] floor = new float[4][], wall = new float[4][];          // the floor, and a wall across the picture 0.6 tiles behind it
            for (int i = 0; i < 4; i++) { float s = i % 2 == 0 ? -6 : 6, t = i < 2 ? -6 : 6; floor[i] = new float[] { s, 0, t }; wall[i] = new float[] { along.x * s + away.x * .4f, i < 2 ? 0 : 6, along.z * s + away.z * .4f }; }
            java.util.function.BiConsumer<float[][], float[]> plain1 = (p, c) -> { };
            if (layer) {
                base = Math.round((m.transformProject(new org.joml.Vector3f(away.x * .4f, 0, away.z * .4f)).y + 1) / 2 * H);
                final int F = flat, G = prog; final org.joml.Matrix4f M = m;
                plain1 = (p, c) -> {
                    glUseProgram(F); corners.clear(); for (float[] q : p) { org.joml.Vector4f o = M.transform(new org.joml.Vector4f(q[0], q[1], q[2], 1)); corners.put(o.x).put(o.y).put(o.z).put(o.w); } corners.flip();
                    glUniform4fv(glGetUniformLocation(F, "at"), corners); glUniform4f(glGetUniformLocation(F, "is"), c[0], c[1], c[2], c[3]); glDisable(GL_CULL_FACE); glDepthFunc(GL_LEQUAL); glDepthMask(c[3] == 1);
                    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4); glDepthMask(true); glDepthFunc(GL_LESS); glEnable(GL_CULL_FACE); glUseProgram(G);
                };
                glBindVertexArray(glGenVertexArrays()); plain1.accept(floor, new float[] { .36f, .23f, .12f, 1 }); if (L == 1) plain1.accept(wall, new float[] { .36f, .23f, .12f, 1 });
            }
            glBindVertexArray(glGenVertexArrays());
            float[][] at = { v, n, we, id, uv }; int[] size = { 3, 3, 4, 4, 2 };
            for (int i = 0; i < 5; i++) if (at[i] != null) { glBindBuffer(GL_ARRAY_BUFFER, glGenBuffers()); glBufferData(GL_ARRAY_BUFFER, at[i], GL_STATIC_DRAW); glEnableVertexAttribArray(i); glVertexAttribPointer(i, size[i], GL_FLOAT, false, 0, 0); }
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, glGenBuffers()); glBufferData(GL_ELEMENT_ARRAY_BUFFER, idx, GL_STATIC_DRAW);
            glDrawElements(GL_TRIANGLES, idx.length, GL_UNSIGNED_INT, 0);
            if (layer && L == 0) plain1.accept(wall, new float[] { .75f, .72f, .66f, .5f });
        }
        if (live != null && System.getenv("DUMP") != null) {          // for the add-on's own test: each cell's picture, depth and camera, in tiles (ThingsintheDark-Addon, java/look-test)
            String[] q = plain.split(","); float high = Float.parseFloat(q[1]), far = Float.parseFloat(q[2]);
            ByteBuffer o = BufferUtils.createByteBuffer(C * H * 4), z = BufferUtils.createByteBuffer(C * H * 4);
            try (DataOutputStream to = new DataOutputStream(new BufferedOutputStream(new FileOutputStream(System.getenv("DUMP"))))) {
                to.writeInt(poses); to.writeInt(lights); to.writeInt(C); to.writeInt(H);
                float[] P = new org.joml.Matrix4f().perspective((float) Math.toRadians(1.9 / (far / 1.5) * 57.3), C / (float) H, .075f, 75).get(new float[16]), V = new org.joml.Matrix4f().lookAt(0, high, far, 0, .93f, 0, 0, 1, 0).get(new float[16]);
                for (float x : P) to.writeFloat(x); for (float x : V) to.writeFloat(x); to.writeFloat(high); to.writeFloat(far); to.writeFloat(1.15f * 1.5f);
                for (int L = 0; L < lights; L++) for (int k = 0; k < poses; k++) { glReadPixels(k * C, (lights - 1 - L) * H, C, H, GL_RGBA, GL_UNSIGNED_BYTE, o.clear()); glReadPixels(k * C, (lights - 1 - L) * H, C, H, GL_DEPTH_COMPONENT, GL_FLOAT, z.clear()); byte[] w1 = new byte[C * H * 4]; o.get(w1); to.write(w1); java.nio.FloatBuffer zf = z.asFloatBuffer(); for (int i = 0; i < C * H; i++) to.writeFloat(zf.get(i)); to.writeFloat(3 + L * .3f); }
            }
        }
        if (glGetError() != 0) { System.out.println("FAIL GL error"); System.exit(1); }
        ByteBuffer o = BufferUtils.createByteBuffer(W * H * lights * 4); glReadPixels(0, 0, W, H * lights, GL_RGBA, GL_UNSIGNED_BYTE, o);
        BufferedImage out = new BufferedImage(W, H * lights, shot == null ? BufferedImage.TYPE_INT_RGB : BufferedImage.TYPE_INT_ARGB);
        for (int y = 0; y < H * lights; y++) for (int x = 0; x < W; x++) { int i = ((H * lights - 1 - y) * W + x) * 4; out.setRGB(x, y, (o.get(i + 3) & 255) << 24 | (o.get(i) & 255) << 16 | (o.get(i + 1) & 255) << 8 | o.get(i + 2) & 255); }
        ImageIO.write(out, "png", new File(a[3])); System.out.println("drawn: " + a[3]);
        if (layer) {          // 8 x 8 dots at a time: how dark the fire makes the floor (bottom row), how much of the faded wall shows over that (top row), how dark the solid wall is
            double[] sum = new double[5], solid = new double[5]; int[] many = new int[5]; double B = Math.round(.36 * 255), full = (.75 * 255 - B) * .5;
            for (int y = 0; y + 8 <= H - base; y += 8) for (int x = 0; x + 8 <= W; x += 8) {
                double with = 0, hard = 0, none = 0; for (int i = 0; i < 64; i++) { int X = x + i % 8, Y = y + i / 8; with += out.getRGB(X, Y) >> 16 & 255; hard += out.getRGB(X, Y + H) >> 16 & 255; none += out.getRGB(X, Y + 2 * H) >> 16 & 255; }
                with /= 64; none /= 64; hard /= 64; double dark = 1 - none / B; if (dark < .004 || dark > .9) continue;
                int k = dark < .03 ? 0 : dark < .1 ? 1 : dark < .3 ? 2 : dark < .6 ? 3 : 4; sum[k] += (with - none) / full; solid[k] += (1 - hard / B) / dark; many[k]++;
            }
            String[] name = { "under 3%", "3 to 10%", "10 to 30%", "30 to 60%", "60 to 90%" }; boolean bad = false;
            for (int k = 0; k < 5; k++) { double m = many[k] == 0 ? 0 : sum[k] / many[k]; System.out.printf("fire %s dark: %.0f%% of the faded wall is there, before a solid wall it is %.0f%% as dark (%d places)%n", name[k], m * 100, solid[k] / many[k] * 100, many[k]); if (k < 2 && m < (k == 0 ? .75 : .5)) bad = true; }
            if (bad) { System.out.println("FAIL the clear edge of the fire hides the faded wall behind it"); System.exit(1); }
        }
    }
}
