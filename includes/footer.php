        </main>
    </div>
</div>
<script>
    (function () {
        var tombol = document.getElementById('tombolTema');
        if (!tombol) { return; }
        tombol.addEventListener('click', function () {
            var akar = document.documentElement;
            var baru = akar.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
            akar.setAttribute('data-bs-theme', baru);
            localStorage.setItem('saksi-tema', baru);
        });
    })();
</script>
</body>
</html>
