"use client";

import * as React from "react";

import { Input } from "@/components/ui/input";
import { onlyDigits } from "@/lib/validation";

type PhoneInputProps = Omit<React.ComponentProps<"input">, "value" | "onChange" | "type"> & {
  value: string;
  onValueChange: (v: string) => void;
};

/** A phone field that only accepts digits (with a `+` allowed for country codes).
 *  Prevents the "letters in a mobile-number field" problem at the input layer. */
export function PhoneInput({ value, onValueChange, maxLength = 14, ...props }: PhoneInputProps) {
  return (
    <Input
      type="tel"
      inputMode="numeric"
      autoComplete="tel"
      maxLength={maxLength}
      value={value}
      onChange={(e) => onValueChange(onlyDigits(e.target.value).slice(0, maxLength))}
      onKeyDown={(e) => {
        // Block obvious non-numeric single-character keys (letters/symbols).
        if (
          e.key.length === 1 &&
          !/[0-9]/.test(e.key) &&
          !e.ctrlKey &&
          !e.metaKey
        ) {
          e.preventDefault();
        }
      }}
      {...props}
    />
  );
}
