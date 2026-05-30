import os
import re
from pypdf import PdfReader, PdfWriter

def auto_scan_and_split(input_pdf_path):
    reader = PdfReader(input_pdf_path)
    total_pages = len(reader.pages)
    
    # Extract file name structure
    base_name = os.path.splitext(os.path.basename(input_pdf_path))[0]
    target_dir = os.path.join("splitted_files", base_name)
    os.makedirs(target_dir, exist_ok=True)
    
    # Regex designed to find things like "Unit 1", "Unit  2", "Chapter 5" at line starts
    unit_pattern = re.compile(r'^\s*(Unit|Chapter)\s+(\d+)', re.IGNORECASE)
    
    # Step 1: Scan pages to find absolute matching coordinates
    discovered_chapters = []
    
    # Optional: Look for an introduction layer on early pages
    intro_found = False
    for page_num in range(min(10, total_pages)): # Look in first 10 pages max
        text = reader.pages[page_num].extract_text() or ""
        if "INTRODUCTION TO THE TEACHER" in text.upper() or "CONTENTS" in text.upper():
            discovered_chapters.append({"ch": "ch0", "start_page": page_num + 1, "desc": "Intro_or_Contents"})
            intro_found = True
            break

    for page_num in range(total_pages):
        text = reader.pages[page_num].extract_text() or ""
        lines = text.split('\n')
        
        for line in lines:
            match = unit_pattern.match(line)
            if match:
                unit_num = int(match.group(2))
                # Offset chapter count index by 1 if ch0 (intro) was written
                ch_id = unit_num if intro_found else (unit_num - 1)
                
                # Deduplicate markers (prevents matching page content text references later)
                if not any(d["desc"] == f"Unit_{unit_num}" for d in discovered_chapters):
                    discovered_chapters.append({
                        "ch": f"ch{ch_id}",
                        "start_page": page_num + 1, # 1-indexed for logging clarity
                        "desc": f"Unit_{unit_num}"
                    })
                break # Move to next page instantly once a chapter marker is tagged

    # Sort array chronologically by page presence
    discovered_chapters.sort(key=lambda x: x["start_page"])
    
    print(f"Mapping Complete! Found {len(discovered_chapters)} sections across {total_pages} pages.")
    print("-" * 60)

    # Step 2: Compile and dump split documents out
    for i, chapter in enumerate(discovered_chapters):
        writer = PdfWriter()
        start_idx = chapter["start_page"] - 1 # Zero-indexing adjustment
        
        if i < len(discovered_chapters) - 1:
            end_idx = discovered_chapters[i + 1]["start_page"] - 1
        else:
            end_idx = total_pages
            
        for page_num in range(start_idx, end_idx):
            writer.add_page(reader.pages[page_num])
            
        output_filename = f"{base_name}_ch{i}.pdf"
        output_file_path = os.path.join(target_dir, output_filename)
        
        with open(output_file_path, "wb") as output_pdf:
            writer.write(output_pdf)
            
        print(f"Generated: {output_file_path} -> {chapter['desc']} (Pages {chapter['start_page']} to {end_idx})")

# Run it
auto_scan_and_split("../../Desktop/z_biology.pdf")