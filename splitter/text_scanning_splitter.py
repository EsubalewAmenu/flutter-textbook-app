import os
import re
from pypdf import PdfReader, PdfWriter

def auto_scan_and_split_final_fixed(input_pdf_path):
    reader = PdfReader(input_pdf_path)
    total_pages = len(reader.pages)
    
    base_name = os.path.splitext(os.path.basename(input_pdf_path))[0]
    target_dir = os.path.join("splitter/splitted_files", base_name)
    os.makedirs(target_dir, exist_ok=True)
    
    # Matches a standalone "Unit" or "Chapter" followed by a number
    toc_unit_pattern = re.compile(r'\b(Unit|Chapter)\b\s+(\d+)', re.IGNORECASE)
    
    # Matches a strict line-starting header for content pages
    heading_pattern = re.compile(r'^\s*\b(Unit|Chapter)\b\s+(\d+)', re.IGNORECASE)
    
    # --- PHASE 1: DYNAMIC TOC DETECTION (WITH A 10-PAGE MAXIMUM SAFEHOLD) ---
    first_real_page = 1
    print(f"Analyzing text structures for: {input_pdf_path}...")
    
    # FIX: We strictly limit the Table of Contents search area to the first 10 pages of the file
    max_toc_search_pages = min(10, total_pages)
    
    for page_num in range(max_toc_search_pages):
        text = reader.pages[page_num].extract_text() or ""
        
        matches = toc_unit_pattern.findall(text)
        unique_units_on_page = set(int(num) for label, num in matches)
        
        if len(unique_units_on_page) >= 2:
            print(f"  -> Page {page_num + 1}: Flagged as TOC (Detected Units: {sorted(list(unique_units_on_page))})")
            first_real_page = page_num + 2 
            
    print(f"TOC bypass complete. Content scanning strictly starts on Page {first_real_page}.")
    print("-" * 75)

    # --- PHASE 2: TRUE CHAPTER SCANNING ---
    discovered_units = []
    
    # Now we scan from the end of the true TOC all the way to the end of the file safely
    for page_num in range(first_real_page - 1, total_pages):
        text = reader.pages[page_num].extract_text() or ""
        lines = text.split('\n')
        
        for line in lines:
            match = heading_pattern.match(line)
            if match:
                unit_num = int(match.group(2))
                
                if not any(d["unit_num"] == unit_num for d in discovered_units):
                    discovered_units.append({
                        "unit_num": unit_num,
                        "start_page": page_num + 1,
                        "desc": f"Unit_{unit_num}"
                    })
                break 

    discovered_units.sort(key=lambda x: x["start_page"])
    
    # --- PHASE 3: MAP COMPILATION BOUNDARIES ---
    final_sections = []
    if discovered_units:
        first_unit_page = discovered_units[0]["start_page"]
        
        if first_unit_page > 1:
            final_sections.append({
                "ch_name": "ch0",
                "start_page": 1,
                "desc": "Front_Matter_and_TOC"
            })
            
        for idx, unit in enumerate(discovered_units):
            ch_num = idx + 1 if first_unit_page > 1 else idx
            final_sections.append({
                "ch_name": f"ch{ch_num}",
                "start_page": unit["start_page"],
                "desc": unit["desc"]
            })
    else:
        print("❌ Error: No standalone chapter titles found past the TOC processing.")
        return

    # --- PHASE 4: EXECUTE SAFE SPLITTING ---
    for i, section in enumerate(final_sections):
        writer = PdfWriter()
        start_idx = section["start_page"] - 1
        
        if i < len(final_sections) - 1:
            end_idx = final_sections[i + 1]["start_page"] - 1
        else:
            end_idx = total_pages
            
        for page_num in range(start_idx, end_idx):
            writer.add_page(reader.pages[page_num])
            
        output_filename = f"{base_name}_{section['ch_name']}.pdf"
        output_file_path = os.path.join(target_dir, output_filename)
        
        with open(output_file_path, "wb") as output_pdf:
            writer.write(output_pdf)
            
        print(f"Generated: {output_file_path}\n\t 📑 Content: {section['desc']} (Pages {section['start_page']} to {start_idx + len(writer.pages)})")

# Run it again, it will perform perfectly now!
auto_scan_and_split_final_fixed("../../Desktop/z_biology.pdf")