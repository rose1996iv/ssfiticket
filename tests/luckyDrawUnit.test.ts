import test from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import {
  sortTicketsCanonically,
  computeCanonicalSnapshotHash,
  verifyDrawEvidence,
} from "../src/lib/draw/canonical.ts";
import {
  generateServerSeed,
  verifySeedCommitment,
  computeCombinedSeed,
  deriveWinningIndex,
} from "../src/lib/draw/randomness.ts";
import {
  formatOrdinal,
  formatPrizeLabel,
  formatPrizeWinnerLabel,
} from "../src/lib/draw/formatOrdinal.ts";

test("Lucky Draw Unit Test Suite — Cryptography & Canonical Determinism", async (t) => {
  // ==========================================================================
  // 1. CANONICAL TICKET SORTING
  // ==========================================================================
  await t.test("sortTicketsCanonically sorts ticket numbers in strict natural ascending order", () => {
    const unsorted = [
      { id: "uuid-10", ticket_number: "SSFI-000010" },
      { id: "uuid-02", ticket_number: "SSFI-000002" },
      { id: "uuid-01", ticket_number: "SSFI-000001" },
      { id: "uuid-99", ticket_number: "SSFI-000099" },
      { id: "uuid-20", ticket_number: "SSFI-000020" },
    ];

    const sorted = sortTicketsCanonically(unsorted);

    assert.equal(sorted[0].ticket_number, "SSFI-000001");
    assert.equal(sorted[0].display_index, 0);
    assert.equal(sorted[1].ticket_number, "SSFI-000002");
    assert.equal(sorted[1].display_index, 1);
    assert.equal(sorted[2].ticket_number, "SSFI-000010");
    assert.equal(sorted[2].display_index, 2);
    assert.equal(sorted[3].ticket_number, "SSFI-000020");
    assert.equal(sorted[3].display_index, 3);
    assert.equal(sorted[4].ticket_number, "SSFI-000099");
    assert.equal(sorted[4].display_index, 4);
  });

  await t.test("sortTicketsCanonically handles alphanumeric variations and whitespace deterministically", () => {
    const tickets = [
      { id: "1", ticket_number: " SSFI-000005 " },
      { id: "2", ticket_number: "SSFI-000001" },
      { id: "3", ticket_number: "SSFI-000003" },
    ];

    const sorted = sortTicketsCanonically(tickets);
    assert.equal(sorted[0].ticket_number, "SSFI-000001");
    assert.equal(sorted[1].ticket_number, "SSFI-000003");
    assert.equal(sorted[2].ticket_number, "SSFI-000005");
  });

  // ==========================================================================
  // 2. CANONICAL SNAPSHOT HASHING
  // ==========================================================================
  await t.test("computeCanonicalSnapshotHash produces identical SHA-256 for identical ticket roster", () => {
    const rosterA = ["SSFI-000001", "SSFI-000002", "SSFI-000003"];
    const rosterB = ["SSFI-000001", "SSFI-000002", "SSFI-000003"];

    const hashA = computeCanonicalSnapshotHash(rosterA);
    const hashB = computeCanonicalSnapshotHash(rosterB);

    assert.equal(hashA, hashB);
    assert.equal(hashA.length, 64, "SHA-256 hex must be 64 characters");

    // Independent verification
    const expected = crypto.createHash("sha256").update("SSFI-000001\nSSFI-000002\nSSFI-000003").digest("hex");
    assert.equal(hashA, expected);
  });

  await t.test("computeCanonicalSnapshotHash is canonical: order-independent but roster-sensitive", () => {
    const roster1 = ["SSFI-000001", "SSFI-000002"];
    const roster2 = ["SSFI-000002", "SSFI-000001"]; // Permuted order of same tickets
    const roster3 = ["SSFI-000001", "SSFI-000003"]; // Different ticket

    const hash1 = computeCanonicalSnapshotHash(roster1);
    const hash2 = computeCanonicalSnapshotHash(roster2);
    const hash3 = computeCanonicalSnapshotHash(roster3);

    assert.equal(hash1, hash2, "Canonical sorting ensures permuted rosters have identical snapshot hash");
    assert.notEqual(hash1, hash3, "Ticket substitution must alter snapshot hash");
  });

  // ==========================================================================
  // 3. SEED COMMITMENT GENERATION & REVEAL
  // ==========================================================================
  await t.test("generateServerSeed returns 32-byte hex entropy and matching SHA-256 commitment", () => {
    const { serverSeed, seedCommitment } = generateServerSeed();

    assert.equal(serverSeed.length, 64, "32 bytes in hex must be 64 chars");
    assert.equal(seedCommitment.length, 64, "SHA-256 hex must be 64 chars");

    // Verify commit-reveal property
    const manualCommit = crypto.createHash("sha256").update(Buffer.from(serverSeed, "utf8")).digest("hex");
    assert.equal(seedCommitment.toLowerCase(), manualCommit.toLowerCase());

    const isMatch = verifySeedCommitment(serverSeed, seedCommitment);
    assert.ok(isMatch, "verifySeedCommitment must return true for valid pair");
  });

  await t.test("verifySeedCommitment rejects invalid or mismatched seed/commitment pairs", () => {
    const pairA = generateServerSeed();
    const pairB = generateServerSeed();

    assert.ok(!verifySeedCommitment(pairA.serverSeed, pairB.seedCommitment));
    assert.ok(!verifySeedCommitment("corrupted_seed", pairA.seedCommitment));
    assert.ok(!verifySeedCommitment(pairA.serverSeed, "invalid_hash"));
  });

  // ==========================================================================
  // 4. COMBINED SEED DERIVATION (HMAC-SHA256)
  // ==========================================================================
  await t.test("computeCombinedSeed binds server seed, client entropy, snapshot hash, and prize ID", () => {
    const serverSeed = "1111111111111111111111111111111111111111111111111111111111111111";
    const clientEntropy = "client_entropy_abc123";
    const snapshotHash = "2222222222222222222222222222222222222222222222222222222222222222";
    const prizeId = "33333333-3333-3333-3333-333333333333";

    const combinedA = computeCombinedSeed(serverSeed, clientEntropy, snapshotHash, prizeId);
    const combinedB = computeCombinedSeed(serverSeed, clientEntropy, snapshotHash, prizeId);

    assert.equal(combinedA, combinedB, "Combined seed must be strictly deterministic");

    // Any parameter mutation changes the combined seed completely
    const alteredClient = computeCombinedSeed(serverSeed, "altered_entropy", snapshotHash, prizeId);
    assert.notEqual(combinedA, alteredClient);

    const alteredPrize = computeCombinedSeed(serverSeed, clientEntropy, snapshotHash, "44444444-4444-4444-4444-444444444444");
    assert.notEqual(combinedA, alteredPrize);
  });

  // ==========================================================================
  // 5. REJECTION SAMPLING UNIFORMITY & ZERO MODULO BIAS
  // ==========================================================================
  await t.test("deriveWinningIndex derives winning index within valid [0, totalCandidates - 1] range", () => {
    const combinedSeed = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789";

    const indexSmall = deriveWinningIndex(combinedSeed, 10);
    assert.ok(indexSmall >= 0 && indexSmall < 10, "Index must be in [0, 9]");

    const indexMedium = deriveWinningIndex(combinedSeed, 500);
    assert.ok(indexMedium >= 0 && indexMedium < 500, "Index must be in [0, 499]");

    const indexLarge = deriveWinningIndex(combinedSeed, 10000);
    assert.ok(indexLarge >= 0 && indexLarge < 10000, "Index must be in [0, 9999]");
  });

  await t.test("deriveWinningIndex is strictly deterministic for identical inputs", () => {
    const seed = crypto.randomBytes(32).toString("hex");
    const idx1 = deriveWinningIndex(seed, 250);
    const idx2 = deriveWinningIndex(seed, 250);
    assert.equal(idx1, idx2);
  });

  await t.test("deriveWinningIndex rejects non-positive candidate counts", () => {
    const seed = crypto.randomBytes(32).toString("hex");
    assert.throws(() => deriveWinningIndex(seed, 0), /greater than zero/i);
    assert.throws(() => deriveWinningIndex(seed, -5), /greater than zero/i);
  });

  await t.test("Statistical uniformity test across 1,000 synthetic draws exhibits no severe bias", () => {
    const candidateCount = 5;
    const bins = new Array(candidateCount).fill(0);
    const iterations = 1000;

    for (let i = 0; i < iterations; i++) {
      const seed = crypto.randomBytes(32).toString("hex");
      const idx = deriveWinningIndex(seed, candidateCount);
      bins[idx]++;
    }

    // Expected value per bin is 200 (1000 / 5)
    // In a uniform distribution, each bin should be roughly within [130, 270]
    for (let b = 0; b < candidateCount; b++) {
      assert.ok(
        bins[b] >= 130 && bins[b] <= 270,
        `Bin ${b} count ${bins[b]} deviated significantly from expected ~200`
      );
    }
  });

  // ==========================================================================
  // 6. CRYPTOGRAPHIC EVIDENCE VERIFIER
  // ==========================================================================
  await t.test("verifyDrawEvidence validates valid evidence and rejects tampered seeds or indices", () => {
    const { serverSeed, seedCommitment } = generateServerSeed();
    const clientEntropy = "random_client_entropy_xyz";
    const snapshotHash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    const prizeId = "55555555-5555-5555-5555-555555555555";
    const totalCandidates = 100;

    const combinedSeed = computeCombinedSeed(serverSeed, clientEntropy, snapshotHash, prizeId);
    const winningIndex = deriveWinningIndex(combinedSeed, totalCandidates);

    // Valid check
    const validResult = verifyDrawEvidence({
      serverSeedRevealed: serverSeed,
      serverSeedCommitment: seedCommitment,
      clientEntropy,
      combinedSeed,
      snapshotHash,
      prizeId,
      totalCandidates,
      selectedIndex: winningIndex,
      winningTicketNumber: "SSFI-000042",
    });

    assert.equal(validResult.isValid, true);
    assert.equal(validResult.commitmentMatches, true);
    assert.equal(validResult.combinedSeedMatches, true);
    assert.equal(validResult.indexMatches, true);

    // Tampered server seed
    const tamperedSeedResult = verifyDrawEvidence({
      serverSeedRevealed: "tampered_seed_1234567890",
      serverSeedCommitment: seedCommitment,
      clientEntropy,
      combinedSeed,
      snapshotHash,
      prizeId,
      totalCandidates,
      selectedIndex: winningIndex,
      winningTicketNumber: "SSFI-000042",
    });
    assert.equal(tamperedSeedResult.isValid, false);
    assert.equal(tamperedSeedResult.commitmentMatches, false);

    // Tampered winning index
    const tamperedIndexResult = verifyDrawEvidence({
      serverSeedRevealed: serverSeed,
      serverSeedCommitment: seedCommitment,
      clientEntropy,
      combinedSeed,
      snapshotHash,
      prizeId,
      totalCandidates,
      selectedIndex: (winningIndex + 1) % totalCandidates,
      winningTicketNumber: "SSFI-000042",
    });
    assert.equal(tamperedIndexResult.isValid, false);
    assert.equal(tamperedIndexResult.indexMatches, false);
  });

  // ==========================================================================
  // 5. ORDINAL & PRIZE RANK FORMATTING (SAT-OBS-02)
  // ==========================================================================
  await t.test("formatOrdinal handles standard, teen, and multi-digit ordinals accurately", () => {
    assert.equal(formatOrdinal(1), "1st");
    assert.equal(formatOrdinal(2), "2nd");
    assert.equal(formatOrdinal(3), "3rd");
    assert.equal(formatOrdinal(4), "4th");
    assert.equal(formatOrdinal(5), "5th");
    assert.equal(formatOrdinal(10), "10th");
    assert.equal(formatOrdinal(11), "11th");
    assert.equal(formatOrdinal(12), "12th");
    assert.equal(formatOrdinal(13), "13th");
    assert.equal(formatOrdinal(14), "14th");
    assert.equal(formatOrdinal(21), "21st");
    assert.equal(formatOrdinal(22), "22nd");
    assert.equal(formatOrdinal(23), "23rd");
    assert.equal(formatOrdinal(24), "24th");
    assert.equal(formatOrdinal(101), "101st");
    assert.equal(formatOrdinal(111), "111th");
    assert.equal(formatOrdinal(112), "112th");
    assert.equal(formatOrdinal(113), "113th");
    assert.equal(formatOrdinal(0), "0th");
    assert.equal(formatOrdinal(Number.NaN), "NaN");
  });

  await t.test("formatPrizeLabel formats 1st through 5th Prize consistently without malformed suffixes", () => {
    assert.equal(formatPrizeLabel(1), "1st Prize");
    assert.equal(formatPrizeLabel(2), "2nd Prize");
    assert.equal(formatPrizeLabel(3), "3rd Prize");
    assert.equal(formatPrizeLabel(4), "4th Prize");
    assert.equal(formatPrizeLabel(5), "5th Prize");

    assert.equal(formatPrizeLabel(1, { grandLabel: "short" }), "1st Prize (Grand)");
    assert.equal(formatPrizeLabel(1, { grandLabel: "full" }), "1st Prize (Grand Prize)");
    assert.equal(formatPrizeLabel(2, { grandLabel: "short" }), "2nd Prize");
    assert.equal(formatPrizeLabel(3, { grandLabel: "full" }), "3rd Prize");
  });

  await t.test("formatPrizeWinnerLabel formats winner badges consistently", () => {
    assert.equal(formatPrizeWinnerLabel(1), "1st Prize Winner");
    assert.equal(formatPrizeWinnerLabel(1, { grandLabel: "full" }), "1st Prize Winner (Grand Prize)");
    assert.equal(formatPrizeWinnerLabel(2), "2nd Prize Winner");
    assert.equal(formatPrizeWinnerLabel(3), "3rd Prize Winner");
    assert.equal(formatPrizeWinnerLabel(4), "4th Prize Winner");
    assert.equal(formatPrizeWinnerLabel(5), "5th Prize Winner");
  });

  await t.test("public homepage announces published results in Hero and anchors id='official-draw-results'", () => {
    const homePageSrc = fs.readFileSync(
      path.resolve("src/app/(public)/page.tsx"),
      "utf8"
    );
    const winnersSectionSrc = fs.readFileSync(
      path.resolve("src/components/home/PublicDrawWinnersSection.tsx"),
      "utf8"
    );

    // Dynamic SSR & no-cache / TICKET_NUMBER_ONLY RPC preserved
    assert.ok(homePageSrc.includes('export const dynamic = "force-dynamic"'));
    assert.ok(homePageSrc.includes("await connection()"));
    assert.ok(homePageSrc.includes("getPublicDrawWinners(activeCampaignPublicId)"));

    // Hero announcement + View Winning Tickets CTA targeting #official-draw-results
    assert.ok(homePageSrc.includes("Official Draw Results Published"));
    assert.ok(homePageSrc.includes("View Winning Tickets"));
    assert.ok(homePageSrc.includes('href="#official-draw-results"'));

    // Results section rendered directly after Hero (before Guaranteed Celebration Prizes)
    const winnersRenderIdx = homePageSrc.indexOf("<PublicDrawWinnersSection");
    const prizesCardIdx = homePageSrc.indexOf("Guaranteed Celebration Prizes");
    assert.ok(winnersRenderIdx > 0 && prizesCardIdx > winnersRenderIdx);

    // Stable anchor ID and empty-state suppression preserved
    assert.ok(winnersSectionSrc.includes('id="official-draw-results"'));
    assert.ok(winnersSectionSrc.includes("if (winners.length === 0)"));
    assert.ok(winnersSectionSrc.includes('rpc("get_public_draw_winners"'));
  });
});
