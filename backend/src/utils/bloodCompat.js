// Which donor groups a recipient can safely receive red cells from.
export const CAN_RECEIVE_FROM = {
  'A+': ['A+', 'A-', 'O+', 'O-'], 'A-': ['A-', 'O-'],
  'B+': ['B+', 'B-', 'O+', 'O-'], 'B-': ['B-', 'O-'],
  'AB+': ['AB+', 'AB-', 'A+', 'A-', 'B+', 'B-', 'O+', 'O-'], 'AB-': ['AB-', 'A-', 'B-', 'O-'],
  'O+': ['O+', 'O-'], 'O-': ['O-'],
};
export const compatibleDonors = (recipient) => CAN_RECEIVE_FROM[recipient] || [];

export function stockSummary(inventory = {}, recipient, units) {
  const exact = Number(inventory[recipient] || 0);
  const compatible = compatibleDonors(recipient).reduce((s, g) => s + Number(inventory[g] || 0), 0);
  return { exact, compatible, exactReady: exact >= units, compatibleReady: compatible >= units };
}
