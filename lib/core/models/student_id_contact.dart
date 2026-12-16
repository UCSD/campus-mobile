class StudentIdContact {
  final String agencyName;
  final String number;
  final bool fullWidth;

  const StudentIdContact(this.agencyName, this.number, {this.fullWidth = false});
}

// Ordered by the physical card's rows. A future contacts API can supply this list.
const studentIdContacts = [
  StudentIdContact('UC San Diego Police', '858-534-4357'),
  StudentIdContact('Emergency', '911'),
  StudentIdContact('Community Svc. Off. Escort', '858-534-9255'),
  StudentIdContact('Counseling and Psychological Svcs', '858-249-0030'),
  StudentIdContact('Campus Emergency Status', '888-308-8273'),
  StudentIdContact('Sexual Assault Resource Center', '858-534-5793'),
  // Current lifeline confirmed at https://www.samhsa.gov/find-help/988.
  StudentIdContact('988 Suicide & Crisis Lifeline', '988', fullWidth: true),
];
