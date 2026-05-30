import os
import re
from pypdf import PdfReader, PdfWriter

def auto_scan_and_split_dynamic_toc(input_pdf_path):
    reader = PdfReader(input_pdf_path)
    total_pages = len(reader.pages)
    
    base_name = os.path.splitext(os.path.basename(input_pdf_path))[0]
    target_dir = os.path.join("splitted_files", base_name)
    os.makedirs(target_dir, exist_ok=True)
    
    # Regex to find things like "Unit 1", "Unit 2", "Chapter 5"
    unit_pattern = re.compile(r'(?:Unit|Chapter)\s+(\d+)', re.IGNORECASE)
    
    # --- PHASE 1: DYNAMICALLY FIND THE END OF THE TOC ---
    first_real_page = 1
    
    print("Pre-scanning document to locate Table of Contents boundaries...")
    for page_num in range(total_pages):
        text = reader.pages[page_num].extract_text() or ""
        
        # Find all unit number mentions on this specific page
        matches = unit_pattern.findall(text)
        # Convert to integers and deduplicate (e.g., ['1', '1', '2'] becomes {1, 2})
        unique_units_on_page = set(int(num) for num in matches)
        
        # IF a page mentions 2 or more different units, it's definitely a TOC page!
        if len(unique_units_on_page) >= 2:
            print(f"  -> Page {page_num + 1}: Flagged as TOC (Found units: {sorted(list(unique_units_on_page))})")
            # Set the threshold to the next page
            first_real_page = page_num + 2 
            
    print(f"TOC bypass completed. Content scanning will begin on Page {first_real_page}.")
    print("-" * 75)

    # --- PHASE 2: SCAN FOR REAL CHAPTER STARTS ---
    discovered_units = []
    
    for page_num in range(first_real_page - 1, total_pages):
        text = reader.pages[page_num].extract_text() or ""
        lines = text.split('\n')
        
        for line in lines:
            # We strictly match at the beginning of a line to ensure it's a heading
            match = re.match(r'^\s*(Unit|Chapter)\s+(\d+)', line, re.IGNORECASE)
            if match:
                unit_num = int(match.group(2))
                
                if not any(d["unit_num"] == unit_num for d in discovered_units):
                    discovered_units.append({
                        "unit_num": unit_num,
                        "start_page": page_num + 1,
                        "desc": f"Unit_{unit_num}"
                    })
                break 

    # Sort real content units chronologically by page number
    discovered_units.sort(key=lambda x: x["start_page"])
    
    # --- PHASE 3: BUILD COMPILATION MAP ---
    final_sections = []
    if discovered_units:
        first_unit_page = discovered_units[0]["start_page"]
        
        # ch0 automatically grabs everything from Page 1 up to the first real unit page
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
        print("❌ Error: Could not dynamically identify content chapters past the TOC processing.")
        return

    # --- PHASE 4: EXECUTE THE SPLIT ---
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
            
        print(f"Generated: {output_file_path}\n\t 📑 Content: {section['desc']} (Pages {section['start_page']} to {section['start_page'] + len(writer.pages) - 1})")

# Run it cleanly!
import sys
auto_scan_and_split_dynamic_toc("../../Desktop/z_biology.pdf")