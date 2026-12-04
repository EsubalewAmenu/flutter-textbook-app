import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import javax.crypto.Cipher;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.PBEKeySpec;
import javax.crypto.spec.SecretKeySpec;

// Generate fixtures with the same Java crypto APIs used by Android, so the
// Swift tests verify cross-platform compatibility rather than a Swift roundtrip.
class GeneratePdfFixtures {
  public static void main(String[] args) throws Exception {
    Path directory = Path.of(args[0]);
    String[] names = {"Grade 1.pdf", "የተማሪ መጽሐፍ.pdf", "Large textbook.pdf", "invalid.pdf"};
    for (int index = 0; index < names.length; index++) {
      String text = index == 3 ? "Not a PDF" : "%PDF-1.7\n" +
          "A textbook page\n".repeat(index == 2 ? 20_000 : 3) + "%%EOF\n";
      byte[] plain = text.getBytes(StandardCharsets.UTF_8);
      String secret = new String(new char[]{
          118, 122, 102, 57, 43, 85, 51, 107, 97, 57, 60, 109, 49, 67, 60, 87
      });
      byte[] salt = "Eye->verEye->ver".getBytes(StandardCharsets.UTF_8);
      byte[] key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA1")
          .generateSecret(new PBEKeySpec((secret + names[index]).toCharArray(), salt, 65_536, 256))
          .getEncoded();
      Cipher cipher = Cipher.getInstance("AES/CBC/PKCS5Padding");
      cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "AES"), new IvParameterSpec(new byte[16]));
      Files.write(directory.resolve(index + ".encrypted"), cipher.doFinal(plain));
      Files.write(directory.resolve(index + ".plain"), plain);
      Files.writeString(directory.resolve(index + ".name"), names[index]);
    }
  }
}
