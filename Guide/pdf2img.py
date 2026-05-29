import fitz
import os

out_dir = r"g:\MyDev\mydailydev\DCN\Project\Guide\ForLLM"
os.makedirs(out_dir, exist_ok=True)

pdf_path = r"g:\MyDev\mydailydev\DCN\Project\Guide\Assignment_2_Compilation.pdf"
doc = fitz.open(pdf_path)

for i, page in enumerate(doc):
    pix = page.get_pixmap(dpi=200)
    out_path = os.path.join(out_dir, f"page_{i+1}.png")
    pix.save(out_path)
    print(f"Saved page {i+1} -> {out_path}")

print(f"Done. Total {len(doc)} pages.")
