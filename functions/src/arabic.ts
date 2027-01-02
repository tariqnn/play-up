/** Notification titles in everyday Jordanian Arabic. `{}` is a name. */
const titles: [string, string][] = [
  ["{} joined your game", "{} دخل مباراتك"],
  ["{} left your match", "{} طلع من مباراتك"],
  ["{} sent you a friend request", "{} بعتلك طلب صداقة"],
  ["{} is playing again", "{} بدو يلعب كمان مرة"],
  ["A spot just opened", "فضي مكان"],
  ["A player joined your booking", "في لاعب دخل حجزك"],
  ["Confirm the score", "أكّد النتيجة"],
  ["Result confirmed", "تأكدت النتيجة"],
  ["A new game needs approval", "في مباراة بدها موافقة"],
  ["Your game is live", "مباراتك صارت ظاهرة للاعبين"],
  ["Your game was not approved", "مباراتك ما انقبلت"],
  ["Your game was cancelled", "انلغت مباراتك"],
  ["Booking requested - cash payment pending", "انبعت طلب الحجز، والدفع كاش"],
  ["New cash booking for {}", "حجز جديد على {}"],
];

/** The Arabic version of a notification title, or the title itself when it has none. */
export function arabicTitle(title: string): string {
  for (const [english, arabic] of titles) {
    const [before, after] = english.split("{}");
    if (after === undefined) {
      if (title === english) return arabic;
    } else if (title.length > before.length + after.length && title.startsWith(before) && title.endsWith(after)) {
      // A function, because a name may hold characters that replace() treats specially.
      return arabic.replace("{}", () => title.slice(before.length, title.length - after.length));
    }
  }
  return title;
}
