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
    
    # Step 1: Scan pages to find absolute matching coordinates for actual units
    discovered_units = []
    
    for page_num in range(total_pages):
        text = reader.pages[page_num].extract_text() or ""
        lines = text.split('\n')
        
        for line in lines:
            match = unit_pattern.match(line)
            if match:
                unit_num = int(match.group(2))
                
                # Deduplicate markers to prevent picking up text references later in the book
                if not any(d["unit_num"] == unit_num for d in discovered_units):
                    discovered_units.append({
                        "unit_num": unit_num,
                        "start_page": page_num + 1,  # 1-indexed for logic tracking
                        "desc": f"Unit_{unit_num}"
                    })
                break  # Move to next page instantly once a structural unit marker is tagged

    # Sort actual content units chronologically by page number
    discovered_units.sort(key=lambda x: x["start_page"])
    
    # Step 2: Inject "ch0" to explicitly map from Page 1 to the first page of Unit 1
    final_sections = []
    if discovered_units:
        first_unit_page = discovered_units[0]["start_page"]
        
        # If Unit 1 starts further down the file, map Page 1 to the start of Unit 1 as ch0
        if first_unit_page > 1:
            final_sections.append({
                "ch_name": "ch0",
                "start_page": 1,
                "desc": "Front_Matter_and_Introduction"
            })
            
        # Append the rest of the units, naming them sequentially (ch1, ch2, etc.)
        for idx, unit in enumerate(discovered_units):
            ch_num = idx + 1 if first_unit_page > 1 else idx
            final_sections.append({
                "ch_name": f"ch{ch_num}",
                "start_page": unit["start_page"],
                "desc": unit["desc"]
            })
    else:
        print("❌ Error: Could not find any dynamic 'Unit' or 'Chapter' markers in this file.")
        return

    print(f"Mapping Complete! Found {len(final_sections)} unique sections across {total_pages} pages.")
    print("-" * 75)

    # Step 3: Compile and dump split documents out
    for i, section in enumerate(final_sections):
        writer = PdfWriter()
        start_idx = section["start_page"] - 1  # Zero-indexing adjustment for pypdf
        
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
            
        print(f"Generated: {output_file_path}\n\t 📑 Content: {section['desc']} (Pages {section['start_page']} to {end_idx})")

# Run it seamlessly
auto_scan_and_split("../../Desktop/z_biology.pdf")