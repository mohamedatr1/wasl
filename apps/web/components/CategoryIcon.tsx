"use client";

import {
  Baby,
  BookOpen,
  Camera,
  Car,
  ChefHat,
  Dumbbell,
  Flower2,
  Footprints,
  Gamepad2,
  Headphones,
  HeartPulse,
  Home,
  Laptop,
  Monitor,
  PawPrint,
  Shirt,
  Smartphone,
  Sparkles,
  Tag,
  Tv,
  Watch,
  type LucideIcon,
} from "lucide-react";
import { cn } from "./cn";

/**
 * Category icon by slug (and backend `icon` value when present).
 * Keyword rules are ordered most-specific first; fallback is a generic tag.
 */
const RULES: Array<[RegExp, LucideIcon]> = [
  [/smartphone|mobile|phone/, Smartphone],
  [/laptop|notebook/, Laptop],
  [/computer|desktop|monitor|pc\b/, Monitor],
  [/audio|headphone|speaker|earbud/, Headphones],
  [/camera|photo/, Camera],
  [/gaming|game|console/, Gamepad2],
  [/tv|television/, Tv],
  [/wearable|watch|smartwatch/, Watch],
  [/sneaker|shoe|footwear/, Footprints],
  [/fashion|clothing|wear|men|women|dress/, Shirt],
  [/beauty|makeup|cosmetic|skincare/, Sparkles],
  [/sport|fitness|gym|workout/, Dumbbell],
  [/book|fiction|literature|novel/, BookOpen],
  [/toy|building|kids/, Baby],
  [/car|auto|vehicle|motorcycle|moto/, Car],
  [/kitchen|cook|culinar|chef/, ChefHat],
  [/garden|plant|herb/, Flower2],
  [/health|pharmacy|medical/, HeartPulse],
  [/pet|animal/, PawPrint],
  [/home|house|living|furniture/, Home],
  [/baby|kids/, Baby],
];

export function categoryIconFor(slug?: string | null, iconName?: string | null): LucideIcon {
  const source = `${iconName ?? ""} ${slug ?? ""}`.toLowerCase();
  for (const [re, Icon] of RULES) {
    if (re.test(source)) return Icon;
  }
  return Tag;
}

export function CategoryIcon({
  slug,
  iconName,
  size = 18,
  className,
}: {
  slug?: string | null;
  iconName?: string | null;
  size?: number;
  className?: string;
}) {
  const Icon = categoryIconFor(slug, iconName);
  return <Icon size={size} strokeWidth={1.9} className={cn("shrink-0", className)} aria-hidden />;
}
