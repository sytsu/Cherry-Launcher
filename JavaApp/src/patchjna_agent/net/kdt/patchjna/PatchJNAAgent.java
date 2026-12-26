package net.kdt.patchjna;

import java.io.*;
import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.IllegalClassFormatException;
import java.lang.instrument.Instrumentation;
import java.lang.reflect.InvocationTargetException;
import java.security.ProtectionDomain;

public class PatchJNAAgent implements ClassFileTransformer {
    public byte[] transform(ClassLoader loader, String className, Class<?> classBeingRedefined,
    ProtectionDomain protectionDomain, byte[] classfileBuffer) throws IllegalClassFormatException {
        // Lambda and hidden classes may have no name
        if (className == null) return null;

        // The launcher reports macOS, so Minecraft 26.3+ edits the Mac menu bar through
        // libjcocoa while it creates its window. iOS has no AppKit and refuses to load that
        // library, which crashed the game. Patch the class here instead of shipping our own
        // copy in launcher.jar: Forge rejects two modules that contain the same package.
        if (className.equals("com/mojang/blaze3d/platform/MacosUtil")) {
            try {
                byte[] stubbed = VoidMethodStubber.stub(classfileBuffer);
                System.out.println("PatchJNAAgent: Disabled Mac menu bar code in MacosUtil");
                return stubbed;
            } catch (Exception e) {
                e.printStackTrace();
                return null;
            }
        }

        byte[] transformeredByteCode = classfileBuffer;
        if (className.equals("com/sun/jna/Platform")) {
            System.out.println("PatchJNAAgent: Replacing class");
            try {
                InputStream inputStream = PatchJNAAgent.class.getClassLoader().getResourceAsStream("com/sun/jna/Platform.class.patch");
                transformeredByteCode = new byte[inputStream.available()];
                DataInputStream dataInputStream = new DataInputStream(inputStream);
                dataInputStream.readFully(transformeredByteCode);
            } catch (Exception e) {
                e.printStackTrace();
            }
        }
        return transformeredByteCode;
    }

    public static void premain(String args, Instrumentation instrumentation) {
        System.out.println("PatchJNAAgent: premain called");
        instrumentation.addTransformer(new PatchJNAAgent());
    }
}
