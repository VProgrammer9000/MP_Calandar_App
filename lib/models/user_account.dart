// An account made on the sign up screen. Accounts are only kept on this
// device. The course said security is not part of the evaluation, so the
// password is saved as it is.
class UserAccount {
  final String id;
  final String name;
  final String email;
  final String password;

  const UserAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'password': password,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      password: json['password'] as String,
    );
  }
}
