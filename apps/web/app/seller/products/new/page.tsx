import { ProductForm } from "@/components/ProductForm";
import { PageHeader } from "@/components/ui";

export default function NewProductPage() {
  return (
    <div>
      <PageHeader
        title="New product"
        description="Add titles in English, French and Arabic, photos, variants and pricing."
      />
      <ProductForm mode="create" />
    </div>
  );
}
