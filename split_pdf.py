import os
from pypdf import PdfReader, PdfWriter

def split_pdf_by_chapters(input_pdf_path):
    # 1. Define the starting page for each unit (1-indexed base)
    unit_mappings = [
        {"ch": "ch0", "name": "Introduction", "start_page": 5},
        {"ch": "ch1", "name": "Unit_1_Sub_fields_of_Biology", "start_page": 13},
        {"ch": "ch2", "name": "Unit_2_Plants", "start_page": 28},
        {"ch": "ch3", "name": "Unit_3_Biochemical_Molecules", "start_page": 48},
        {"ch": "ch4", "name": "Unit_4_Cell_Cycle", "start_page": 64},
        {"ch": "ch5", "name": "Unit_5_Human_Biology", "start_page": 73},
        {"ch": "ch6", "name": "Unit_6_Ecological_Interactions", "start_page": 98}
    ]
    
    # 2. Extract base file name without extension (e.g., 'z_biology')
    base_name = os.path.splitext(os.path.basename(input_pdf_path))[0]
    
    # 3. Setup the directory structure: splitted_files/z_biology/
    target_dir = os.path.join("splitted_files", base_name)
    os.makedirs(target_dir, exist_ok=True)
    
    reader = PdfReader(input_pdf_path)
    total_pages = len(reader.pages)
    
    print(f"Directory ready: {target_dir}\nStarting compilation...")
    print("-" * 50)
    
    # 4. Iterate and split
    for i, unit in enumerate(unit_mappings):
        writer = PdfWriter()
        
        # Convert to 0-indexed integer for pypdf page processing
        start_idx = unit["start_page"] - 1  
        
        if i < len(unit_mappings) - 1:
            end_idx = unit_mappings[i + 1]["start_page"] - 1
        else:
            end_idx = total_pages  
            
        # Add the relevant page spectrum to the target document
        for page_num in range(start_idx, end_idx):
            writer.add_page(reader.pages[page_num])
            
        # 5. Build dynamic filename: base_name + chX.pdf (e.g., z_biology_ch0.pdf)
        output_filename = f"{base_name}_{unit['ch']}.pdf"
        output_file_path = os.path.join(target_dir, output_filename)
        
        with open(output_file_path, "wb") as output_pdf:
            writer.write(output_pdf)
            
        print(f"Generated: {output_file_path} | {unit['name']} (Pages {unit['start_page']}-{end_idx})")

# Execute the updated script
split_pdf_by_chapters("../../Desktop/z_biology.pdf")