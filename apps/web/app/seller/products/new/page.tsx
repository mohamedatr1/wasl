import { ProductForm } from "@/components/ProductForm";
import { PageHeader } from "@/components/ui";

export default function NewProductPage() {
  return (
    <div>
      <PageHeader
        title="New product"
        description="Localized titles and descriptions, photos by URL, variants with price and stock."
      />
      <ProductForm mode="create" />
    </div>
  );
}
