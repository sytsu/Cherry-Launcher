package net.kdt.patchjna;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;

/**
 * Rewrites a class so that every static void method returns immediately.
 *
 * Working on the class Minecraft ships, instead of replacing it with our own
 * copy, keeps all its members. A game update that adds one therefore can't
 * cause a NoSuchMethodError.
 *
 * Must stay Java 8 compatible: the agent also runs with old Minecraft versions.
 */
final class VoidMethodStubber {
    private static final int ACC_STATIC = 0x0008;
    private static final int ACC_ABSTRACT_OR_NATIVE = 0x0400 | 0x0100;

    private VoidMethodStubber() {
    }

    static byte[] stub(byte[] classFile) throws IOException {
        DataInputStream in = new DataInputStream(new ByteArrayInputStream(classFile));
        ByteArrayOutputStream bytes = new ByteArrayOutputStream(classFile.length);
        DataOutputStream out = new DataOutputStream(bytes);

        out.writeInt(in.readInt());   // magic
        out.writeInt(in.readInt());   // minor and major version
        String[] utf8 = copyConstantPool(in, out);
        copy(in, out, 6);             // access flags, this class, super class
        int interfaces = copyShort(in, out);
        copy(in, out, interfaces * 2);

        int fields = copyShort(in, out);
        for (int i = 0; i < fields; i++) {
            copy(in, out, 6);
            copyAttributes(in, out);
        }

        int methods = copyShort(in, out);
        for (int i = 0; i < methods; i++) {
            int access = copyShort(in, out);
            String name = utf8[copyShort(in, out)];
            String descriptor = utf8[copyShort(in, out)];
            boolean stub = (access & ACC_STATIC) != 0
                && (access & ACC_ABSTRACT_OR_NATIVE) == 0
                && !name.startsWith("<")
                && descriptor.endsWith(")V");
            if (stub) {
                stubCode(in, out, utf8, argumentSlots(descriptor));
            } else {
                copyAttributes(in, out);
            }
        }

        copyAttributes(in, out);
        return bytes.toByteArray();
    }

    /** Copies a method's attributes, replacing its body with a single return. */
    private static void stubCode(DataInputStream in, DataOutputStream out, String[] utf8, int maxLocals)
    throws IOException {
        int count = copyShort(in, out);
        for (int i = 0; i < count; i++) {
            int name = copyShort(in, out);
            int length = in.readInt();
            if ("Code".equals(utf8[name])) {
                skip(in, length);
                out.writeInt(13);
                out.writeShort(0);          // max_stack
                out.writeShort(maxLocals);
                out.writeInt(1);            // code_length
                out.writeByte(0xb1);        // return
                out.writeShort(0);          // exception table
                out.writeShort(0);          // attributes
            } else {
                out.writeInt(length);
                copy(in, out, length);
            }
        }
    }

    /** Copies the constant pool and returns its strings by index. */
    private static String[] copyConstantPool(DataInputStream in, DataOutputStream out) throws IOException {
        int count = copyShort(in, out);
        String[] utf8 = new String[count];
        for (int i = 1; i < count; i++) {
            int tag = in.readUnsignedByte();
            out.writeByte(tag);
            switch (tag) {
                case 1:   // Utf8
                    utf8[i] = in.readUTF();
                    out.writeUTF(utf8[i]);
                    break;
                case 5:   // Long
                case 6:   // Double
                    copy(in, out, 8);
                    i++;  // these take two entries
                    break;
                case 7:   // Class
                case 8:   // String
                case 16:  // MethodType
                case 19:  // Module
                case 20:  // Package
                    copy(in, out, 2);
                    break;
                case 15:  // MethodHandle
                    copy(in, out, 3);
                    break;
                case 3:   // Integer
                case 4:   // Float
                case 9:   // Fieldref
                case 10:  // Methodref
                case 11:  // InterfaceMethodref
                case 12:  // NameAndType
                case 17:  // Dynamic
                case 18:  // InvokeDynamic
                    copy(in, out, 4);
                    break;
                default:
                    throw new IOException("Unknown constant pool tag " + tag);
            }
        }
        return utf8;
    }

    private static int argumentSlots(String descriptor) {
        int slots = 0;
        for (int i = 1; descriptor.charAt(i) != ')'; i++) {
            char type = descriptor.charAt(i);
            boolean array = type == '[';
            while (descriptor.charAt(i) == '[') i++;
            if (descriptor.charAt(i) == 'L') i = descriptor.indexOf(';', i);
            slots += !array && (type == 'J' || type == 'D') ? 2 : 1;
        }
        return slots;
    }

    private static void copyAttributes(DataInputStream in, DataOutputStream out) throws IOException {
        int count = copyShort(in, out);
        for (int i = 0; i < count; i++) {
            copy(in, out, 2);
            int length = in.readInt();
            out.writeInt(length);
            copy(in, out, length);
        }
    }

    private static int copyShort(DataInputStream in, DataOutputStream out) throws IOException {
        int value = in.readUnsignedShort();
        out.writeShort(value);
        return value;
    }

    private static void copy(DataInputStream in, DataOutputStream out, int length) throws IOException {
        byte[] buffer = new byte[length];
        in.readFully(buffer);
        out.write(buffer);
    }

    private static void skip(DataInputStream in, int length) throws IOException {
        in.readFully(new byte[length]);
    }
}
