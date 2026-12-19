import { NextRequest } from "next/server";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { proxy } from "@/proxy";
import PrivacyPage from "@/app/(legal)/privacy/page";

describe("Public legal pages", () => {
  for (const host of ["beyond-track.online", "www.beyond-track.online"]) {
    for (const path of ["/privacy", "/privacy?hl=en", "/terms", "/robots.txt"]) {
      it(`serves ${host}${path} without a session`, () => {
        const response = proxy(new NextRequest(`https://${host}${path}`));
        expect(response.status).toBe(200);
        expect(response.headers.get("location")).toBeNull();
        expect(response.headers.get("x-middleware-next")).toBe("1");
      });
    }
  }

  it("renders a visible English heading and the Arabic policy without JavaScript", () => {
    const html = renderToStaticMarkup(createElement(PrivacyPage));
    expect(html).toMatch(/^<h1[^>]*>Privacy Policy<\/h1>/);
    expect(html).toContain("سياسة الخصوصية");
    expect(html).toContain("BEYOND TRACK");
    expect(html).toContain("الاحتفاظ بالبيانات");
    expect(html).toContain("حذفها");
  });

  it("keeps private pages and data behind authentication", () => {
    for (const path of ["/privacy/private", "/requests"]) {
      const result = proxy(new NextRequest("https://www.beyond-track.online" + path));
      expect(result.status).toBe(307);
      expect(new URL(result.headers.get("location")!).pathname).toBe("/login");
    }
    expect(proxy(new NextRequest("https://www.beyond-track.online/api/v1/pages/me")).status).toBe(401);
  });
});
