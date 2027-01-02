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

// PLAIN="turn,height,far" (environment): as Project Viewpoint draws it, from so many tiles away and so high: its skin only, lit, see-through as a fine grid (tools/sim/plain.*).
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
    static int unit(int type, String src, String name) {
        int id = glCreateShader(type); glShaderSource(id, src); glCompileShader(id);
        String log = glGetShaderInfoLog(id);
        if (!log.isBlank()) System.out.println(name + ": " + log);
        if (glGetShaderi(id, GL_COMPILE_STATUS) == 0) { System.out.println("FAIL " + name + " does not compile"); System.exit(1); }
        return id;
    }
    public static void main(String[] a) throws Exception {
        String game = "media/shaders", plain = System.getenv("PLAIN");
        GLFW.glfwInit(); GLFW.glfwWindowHint(GLFW.GLFW_VISIBLE, 0);
        long w = GLFW.glfwCreateWindow(64, 64, "", 0, 0); GLFW.glfwMakeContextCurrent(w); GL.createCapabilities();
        System.out.println(glGetString(GL_RENDERER));
        int prog = glCreateProgram();
        glAttachShader(prog, unit(GL_VERTEX_SHADER, source(plain == null ? Path.of(a[0], "FMGTitDMimicProbe.vert") : Path.of(a[4], "plain.vert"), game), "vert"));
        glAttachShader(prog, unit(GL_FRAGMENT_SHADER, source(plain == null ? Path.of(a[0], "FMGTitDMimicProbe.frag") : Path.of(a[4], "plain.frag"), game), "frag"));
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
        for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) { int c = im.getRGB(x, y); px.put((byte) (c >> 16)).put((byte) (c >> 8)).put((byte) c).put((byte) (plain == null ? 255 : c >>> 24)); } px.flip();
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
        for (int L = 0; L < lights; L++) for (int k = 0; k < poses; k++) {
            int X = k * C, Y = (lights - 1 - L) * H; glViewport(X, Y, C, H); glScissor(X, Y, C, H); glClearColor(back[L][0], back[L][1], back[L][2], shot == null ? 1 : 0); glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            org.joml.Matrix4f m = new org.joml.Matrix4f().ortho(-1.05f, 1.05f, -.67f, 1.83f, -10, 10).rotateX((float) Math.toRadians(30)).rotateY((float) Math.toRadians(k % 2 == 0 ? 200 : 45)).scale(-1, 1, 1);
            if (plain != null) { String[] q = plain.split(","); float far = Float.parseFloat(q[2]) / 1.5f, high = Float.parseFloat(q[1]) / 1.5f; m = new org.joml.Matrix4f().perspective((float) Math.toRadians(1.9 / far * 57.3), C / (float) H, .05f, 50).lookAt(0, high, far, 0, .62f, 0, 0, 1, 0).rotateY((float) Math.toRadians(Float.parseFloat(q[0]) + (k % 2 == 0 ? 0 : 55))).scale(-1, 1, 1); }
            if (shot != null) m = new org.joml.Matrix4f().ortho(-1, 1, cam[3] - 1, cam[3] + 1, -10, 10).rotateX((float) Math.toRadians(cam[1])).rotateY((float) Math.toRadians(cam[0])).scale(-1, 1, 1);
            glUniformMatrix4fv(glGetUniformLocation(prog, "ModelViewProjection"), false, m.get(new float[16]));
            glUniformMatrix4fv(glGetUniformLocation(prog, "MatrixPalette"), false, pal[k]);
            glUniform1f(glGetUniformLocation(prog, "Alpha"), 1); glUniform3f(glGetUniformLocation(prog, "TintColour"), 1, 1, 1); glUniform3f(glGetUniformLocation(prog, "AmbientColour"), amb[L], amb[L], amb[L]);
            for (int i = 0; i < 5; i++) { glUniform3f(glGetUniformLocation(prog, "Light" + i + "Direction"), .4f, 1, i == 0 ? .5f : -.5f); float c = i < 2 ? sun[L] : 0; glUniform3f(glGetUniformLocation(prog, "Light" + i + "Colour"), c, c, c); }
            glBindVertexArray(glGenVertexArrays());
            float[][] at = { v, n, we, id, uv }; int[] size = { 3, 3, 4, 4, 2 };
            for (int i = 0; i < 5; i++) if (at[i] != null) { glBindBuffer(GL_ARRAY_BUFFER, glGenBuffers()); glBufferData(GL_ARRAY_BUFFER, at[i], GL_STATIC_DRAW); glEnableVertexAttribArray(i); glVertexAttribPointer(i, size[i], GL_FLOAT, false, 0, 0); }
            glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, glGenBuffers()); glBufferData(GL_ELEMENT_ARRAY_BUFFER, idx, GL_STATIC_DRAW);
            glDrawElements(GL_TRIANGLES, idx.length, GL_UNSIGNED_INT, 0);
            if (plain != null) {          // its shining eyes and teeth, as FMGThingsInTheDarkMimicProbeLimbs.lua draws them: over everything, only those that face the camera
                float[] same = new float[960]; for (int b = 0; b < 60; b++) for (int i = 0; i < 4; i++) same[b * 16 + i * 5] = 1;
                glUniformMatrix4fv(glGetUniformLocation(prog, "MatrixPalette"), false, same); glUniform3f(glGetUniformLocation(prog, "AmbientColour"), 1, 1, 1); glDisable(GL_DEPTH_TEST); glDisable(GL_CULL_FACE);
                org.joml.Vector3f eye = new org.joml.Matrix4f(m).invert().transformProject(new org.joml.Vector3f(0, 0, -1));
                for (String l : Files.readAllLines(Path.of(a[3] + ".glow"))) { String[] q = l.split(" "); if (Integer.parseInt(q[0]) != k) continue;
                    float[] g = new float[15]; for (int i = 0; i < 15; i++) g[i] = Float.parseFloat(q[i + 2]);
                    org.joml.Vector3f mid = new org.joml.Vector3f((g[0] + g[6]) / 2, (g[1] + g[7]) / 2, (g[2] + g[8]) / 2), to = new org.joml.Vector3f(eye).sub(mid).normalize(), way = new org.joml.Vector3f(g[12], g[13], g[14]).sub(mid).normalize();
                    if (to.dot(way) < .15f) continue;
                    BufferedImage t = ImageIO.read(new File(a[0] + "/../textures/fmg_titd_mimicprobe_glow/glow_" + q[1] + ".png")); ByteBuffer o = BufferUtils.createByteBuffer(t.getWidth() * t.getHeight() * 4);
                    for (int y = 0; y < t.getHeight(); y++) for (int x = 0; x < t.getWidth(); x++) { int c = t.getRGB(x, y); o.put((byte) (c >> 16)).put((byte) (c >> 8)).put((byte) c).put((byte) (c >>> 24)); } o.flip();
                    int old = glGetInteger(GL_TEXTURE_BINDING_2D); glBindTexture(GL_TEXTURE_2D, glGenTextures()); glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, t.getWidth(), t.getHeight(), 0, GL_RGBA, GL_UNSIGNED_BYTE, o); glGenerateMipmap(GL_TEXTURE_2D);
                    glBindVertexArray(glGenVertexArrays()); float[][] quad = { { g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7], g[8], g[9], g[10], g[11] }, { 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0 }, { 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0 }, new float[16], { 0, 0, 1, 0, 1, 1, 0, 1 } };
                    for (int i = 0; i < 5; i++) { glBindBuffer(GL_ARRAY_BUFFER, glGenBuffers()); glBufferData(GL_ARRAY_BUFFER, quad[i], GL_STATIC_DRAW); glEnableVertexAttribArray(i); glVertexAttribPointer(i, size[i], GL_FLOAT, false, 0, 0); }
                    glDrawArrays(GL_TRIANGLE_FAN, 0, 4); glBindTexture(GL_TEXTURE_2D, old);
                }
                glEnable(GL_DEPTH_TEST); glEnable(GL_CULL_FACE);
            }
        }
        if (glGetError() != 0) { System.out.println("FAIL GL error"); System.exit(1); }
        ByteBuffer o = BufferUtils.createByteBuffer(W * H * lights * 4); glReadPixels(0, 0, W, H * lights, GL_RGBA, GL_UNSIGNED_BYTE, o);
        BufferedImage out = new BufferedImage(W, H * lights, shot == null ? BufferedImage.TYPE_INT_RGB : BufferedImage.TYPE_INT_ARGB);
        for (int y = 0; y < H * lights; y++) for (int x = 0; x < W; x++) { int i = ((H * lights - 1 - y) * W + x) * 4; out.setRGB(x, y, (o.get(i + 3) & 255) << 24 | (o.get(i) & 255) << 16 | (o.get(i + 1) & 255) << 8 | o.get(i + 2) & 255); }
        ImageIO.write(out, "png", new File(a[3])); System.out.println("drawn: " + a[3]);
    }
}
