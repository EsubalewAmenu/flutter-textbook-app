import os
import re
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.padding import PKCS7

def derive_aes_key(password_str, filename_str, salt):
    """
    Replicates the Java PBKDF2WithHmacSHA1 key derivation logic.
    Combines the password and the filename exactly as your Java code did.
    """
    full_password = f"{password_str}{filename_str}".encode('utf-8')
    
    kdf = PBKDF2HMAC(
        algorithm=hashes.SHA1(),
        length=32,  # 256 bits / 8
        salt=salt,
        iterations=65536
    )
    return kdf.derive(full_password)

def encrypt_pdf_file(input_path, output_path, password):
    """
    Encrypts a file matching the Java AES/CBC/PKCS5Padding implementation.
    """
    # Hardcoded 16-byte salt matching your Java code
    salt = bytes([69, 121, 101, 45, 62, 118, 101, 114, 69, 121, 101, 45, 62, 118, 101, 114])
    filename = os.path.basename(input_path)
    
    # Derive key using the combined string (password + filename)
    key = derive_aes_key(password, filename, salt)
    
    # Legacy Java zero IV initialization specification
    iv = b'\x00' * 16 
    
    cipher = Cipher(algorithms.AES(key), modes.CBC(iv))
    encryptor = cipher.encryptor()
    padder = PKCS7(128).padder() # PKCS7 is identical to PKCS5 for 128-bit block sizes
    
    with open(input_path, 'rb') as f_in, open(output_path, 'wb') as f_out:
        while chunk := f_in.read(64):  # Match the 64-byte stream reading buffer chunk
            padded_data = padder.update(chunk)
            if padded_data:
                f_out.write(encryptor.update(padded_data))
                
        # Finalize padding block transformations
        final_padded = padder.finalize()
        f_out.write(encryptor.update(final_padded) + encryptor.finalize())

def batch_encrypt_folders(password="vzf9+U3ka9<m1C<W"):
    """
    Crawls subdirectories inside 'splitted_files'. If a textbook folder doesn't 
    have an 'encrypted' subfolder, it automatically secures all PDFs within it.
    """
    # 1. Get the directory where 'cryptography_enc_dec.py' actually lives (the 'splitter' folder)
    script_dir = os.path.dirname(os.path.abspath(__file__))
    
    # 2. Force the root folder path to be exactly inside that same folder
    root_folder = os.path.join(script_dir, "splitted_files")

    if not os.path.exists(root_folder):
        print(f"❌ Error: Root directory '{root_folder}' not found.")
        return

    # Scan directories directly beneath the root path
    for item in os.listdir(root_folder):
        dir_path = os.path.join(root_folder, item)
        
        if os.path.isdir(dir_path):
            encrypted_zone = os.path.join(dir_path, "encrypted")
            
            # Skip evaluation if the security zone already exists
            if os.path.exists(encrypted_zone):
                print(f"⏩ Skipping '{item}': 'encrypted' directory already exists.")
                continue
                
            print(f"\n🔒 Securing Directory: {item}")
            print("-" * 60)
            
            # Create target encrypted drop directory path safely
            os.makedirs(encrypted_zone, exist_ok=True)
            
            # Isolate all raw generated unencrypted PDF files inside the textbook folder
            target_files = [f for f in os.listdir(dir_path) if f.lower().endswith('.pdf')]
            
            for file_name in target_files:
                input_file_path = os.path.join(dir_path, file_name)
                
                # Java logic: strip '.pdf' suffix by substring indexing (-3 from length)
                # leaving the raw file name base without extension as the output target name
                encrypted_output_name = file_name[:-4] 
                output_file_path = os.path.join(encrypted_zone, encrypted_output_name)
                
                encrypt_pdf_file(input_file_path, output_file_path, password)
                print(f" ✅ Encrypted: {file_name} -> encrypted/{encrypted_output_name}")

# Run the batch loop processor cleanly
batch_encrypt_folders()