import java.lang.classfile.ClassFile;
import java.lang.classfile.ClassModel;
import java.lang.classfile.ClassTransform;
import java.lang.classfile.Opcode;
import java.lang.classfile.instruction.ReturnInstruction;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.atomic.AtomicInteger;

public class Rewrite {
    public static void main(String[] args) throws Exception {
        ClassFile classFile = ClassFile.of();
        ClassModel source = classFile.parse(Files.readAllBytes(Path.of(args[0])));
        if (!source.thisClass().asInternalName().equals("org/hookbook/dexbuild/Score")) {
            throw new IllegalArgumentException("Expected the fixture Score class");
        }

        AtomicInteger returns = new AtomicInteger();
        ClassTransform transform = ClassTransform.transformingMethodBodies(
                method -> method.methodName().equalsString("value")
                        && method.methodType().equalsString("(I)I"),
                (builder, element) -> {
                    if (element instanceof ReturnInstruction instruction
                            && instruction.opcode() == Opcode.IRETURN) {
                        builder.iconst_1().iadd();
                        returns.incrementAndGet();
                    }
                    builder.with(element);
                });
        byte[] transformed = classFile.transformClass(source, transform);
        if (returns.get() != 1) {
            throw new IllegalStateException("Expected precisely one changed return");
        }
        var errors = classFile.verify(transformed);
        if (!errors.isEmpty()) {
            throw new IllegalStateException(errors.toString());
        }
        Files.write(Path.of(args[1]), transformed);
        System.out.println("Changed one integer return in Score.value(I)I");
    }
}
