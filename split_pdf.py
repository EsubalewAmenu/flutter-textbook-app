from pypdf import PdfReader, PdfWriter

def split_pdf_by_units(input_pdf_path):
    # Define the starting page for each unit (1-indexed based on your context)
    # The dictionary maps the Unit Name to its starting page number.
    unit_mappings = [
        {"name": "Introduction", "start_page": 5},
        {"name": "Unit_1_Sub_fields_of_Biology", "start_page": 13},
        {"name": "Unit_2_Plants", "start_page": 28},
        {"name": "Unit_3_Biochemical_Molecules", "start_page": 48},
        {"name": "Unit_4_Cell_Cycle", "start_page": 64},
        {"name": "Unit_5_Human_Biology", "start_page": 73},
        {"name": "Unit_6_Ecological_Interactions", "start_page": 98}
    ]
    
    reader = PdfReader(input_pdf_path)
    total_pages = len(reader.pages)
    
    for i, unit in enumerate(unit_mappings):
        writer = PdfWriter()
        
        # Determine the page range for the current unit
        start_idx = unit["start_page"] - 1  # Convert to 0-indexed for pypdf
        
        if i < len(unit_mappings) - 1:
            end_idx = unit_mappings[i + 1]["start_page"] - 1
        else:
            end_idx = total_pages  # Go until the end of the document for the last unit
            
        # Add pages to the specific unit writer
        for page_num in range(start_idx, end_idx):
            writer.add_page(reader.pages[page_num])
            
        # Save the new split PDF
        output_filename = f"{unit['name']}.pdf"
        with open(output_filename, "wb") as output_pdf:
            writer.write(output_pdf)
            
        print(f"Successfully created: {output_filename} (Pages {unit['start_page']} to {end_idx})")

# Execute the function (Ensure 'z_biology.pdf' is in your directory)
split_pdf_by_units("../../Desktop/z_biology.pdf")