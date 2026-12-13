import { expect, it } from "vitest";
import { preferencesSchema } from "@/lib/validation";

const preferences = [0, 1, 2].map((type) => ({
  type, inApp: true, email: false, whatsapp: false,
}));

it("does not invent an OTP setting when only notifications change", () => {
  expect(preferencesSchema.parse({ preferences })).toEqual({ preferences });
});
it("allows an explicit OTP edit without resending notification policies", () => {
  expect(preferencesSchema.parse({ otpEnabled: false })).toEqual({ otpEnabled: false });
  expect(preferencesSchema.parse({ preferences, otpEnabled: true })).toEqual({ preferences, otpEnabled: true });
});
it("rejects empty and incomplete updates", () => {
  expect(preferencesSchema.safeParse({}).success).toBe(false);
  expect(preferencesSchema.safeParse({ preferences: preferences.slice(0, 2) }).success).toBe(false);
});
