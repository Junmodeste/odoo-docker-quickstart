from odoo.tests import TransactionCase, new_test_user, tagged


@tagged("post_install", "-at_install")
class TestQuickstartExample(TransactionCase):
    def test_create_and_compute(self):
        record = self.env["quickstart.example"].create({"name": "Bonjour Abidjan"})
        self.assertEqual(record.name_length, 15)
        record.name = "Dakar"
        self.assertEqual(record.name_length, 5)

    def test_order_by_name(self):
        model = self.env["quickstart.example"]
        model.create([{"name": "Lomé"}, {"name": "Bamako"}])
        names = model.search([("name", "in", ["Lomé", "Bamako"])]).mapped("name")
        self.assertEqual(names, ["Bamako", "Lomé"])

    def test_internal_user_access(self):
        # Fails if the access file (ir.model.access.csv, or ir.access.csv on Odoo 20) is not loaded.
        user = new_test_user(self.env, login="qs_user", groups="base.group_user")
        record = self.env["quickstart.example"].with_user(user).create({"name": "Cotonou"})
        record.unlink()
