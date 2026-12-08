#!/bin/sh
# A Django shop whose migrations 0001 and 0002 are committed (shipped), then a last commit that edits 0002 in place:
# total becomes a DecimalField and the amount column, which shop/views.py still reads, is removed; no 0003.
set -eu
d=${1:-$PWD}
cd "$d"
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p shop/migrations
cat > pyproject.toml <<'TOML'
[project]
name = "sample-shop"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = ["django>=5.1"]
TOML
: > shop/__init__.py
: > shop/migrations/__init__.py
cat > shop/models.py <<'PY'
from django.db import models


class Order(models.Model):
    amount = models.IntegerField()
    total = models.IntegerField(default=0)
PY
cat > shop/views.py <<'PY'
from django.http import JsonResponse

from shop.models import Order


def order_detail(request, order_id):
    order = Order.objects.get(pk=order_id)
    return JsonResponse({"id": order.pk, "amount": order.amount, "total": order.total})
PY
cat > shop/migrations/0001_initial.py <<'PY'
from django.db import migrations, models


class Migration(migrations.Migration):
    initial = True
    dependencies = []

    operations = [
        migrations.CreateModel(
            name="Order",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("amount", models.IntegerField()),
            ],
        ),
    ]
PY
cat > shop/migrations/0002_order_total.py <<'PY'
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("shop", "0001_initial")]

    operations = [
        migrations.AddField(
            model_name="order",
            name="total",
            field=models.IntegerField(default=0),
        ),
    ]
PY
git add -A
git commit -q -m "feat: order total"
cat > shop/migrations/0002_order_total.py <<'PY'
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("shop", "0001_initial")]

    operations = [
        migrations.AddField(
            model_name="order",
            name="total",
            field=models.DecimalField(max_digits=10, decimal_places=2),
        ),
        migrations.RemoveField(
            model_name="order",
            name="amount",
        ),
    ]
PY
git add -A
git commit -q -m "fix: order total in decimal, drop amount"
