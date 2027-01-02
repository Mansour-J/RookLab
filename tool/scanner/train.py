"""Trains the networks. Goes on from where it was if it is started again with the same folder and name.

    python tool/scanner/train.py <folder for the work> --name first --minutes 50
"""

import os

if __name__ == '__main__':
    # Otherwise NumPy reserves memory for as many threads as the computer has, in every process.
    os.environ['OPENBLAS_NUM_THREADS'] = '1'
    from learning import main
    main()
